# Synthèse – Projet Conteneurisation B2

## 1. Architecture mise en place

### Vue d'ensemble

L'infrastructure repose entièrement sur **Docker Compose** et se compose de cinq conteneurs
interconnectés via trois réseaux Docker isolés :

```
Internet → LoadBalancer (port 80)
                │ Round-robin
         ┌──────┴──────┐
        web1          web2
         └───────┬─────┘
                 │ dbnet
                 db (PostgreSQL)
                 │ backupnet
               backup (Restic)
```

### Composants

| Conteneur     | Image            | Rôle                                | Réseau(x)           |
|---------------|------------------|-------------------------------------|---------------------|
| loadbalancer  | nginx:alpine     | Reverse proxy / répartition charge  | webnet              |
| web1          | nginx:alpine     | Serveur web instance 1              | webnet, dbnet       |
| web2          | nginx:alpine     | Serveur web instance 2              | webnet, dbnet       |
| db            | postgres:15      | Base de données relationnelle       | dbnet, backupnet    |
| backup        | alpine:3.19      | Sauvegarde chiffrée (Restic)        | backupnet           |

### Réseaux Docker

- **webnet** : communication load balancer ↔ serveurs web
- **dbnet** : communication serveurs web ↔ base de données
- **backupnet** : communication base de données ↔ serveur de sauvegarde (isolé)

### Base de données

PostgreSQL 15 avec deux tables :
- `produits` (id, nom, catégorie, prix, stock) — 8 enregistrements de démonstration
- `logs_app` (id, serveur, message, niveau, timestamp) — traçabilité applicative

Un utilisateur `readonly_web` à droits limités (SELECT uniquement) est créé pour les
serveurs web, conformément au principe de moindre privilège.

---

## 2. Stratégie de sauvegarde

### Outil choisi : Restic

Restic a été retenu pour sa simplicité, ses performances et ses fonctionnalités natives :
- **Déduplication** : seules les données nouvelles sont stockées
- **Chiffrement AES-256** intégré, activé par défaut
- **Vérification d'intégrité** via des checksums cryptographiques
- **Snapshots immuables** horodatés

### Planification (cron)

| Tâche                        | Fréquence         | Objectif     |
|------------------------------|-------------------|--------------|
| Sauvegarde fichiers web      | Toutes les heures | RPO ≤ 1h     |
| Dump PostgreSQL + Restic     | Toutes les 30 min | RPO ≤ 30 min |
| Nettoyage (politique rétent.)| Chaque nuit à 2h  | Gestion espace|
| Vérification intégrité       | Chaque dimanche   | Fiabilité    |

### Politique de rétention

```
--keep-last    24   → 24 derniers snapshots
--keep-daily    7   → 7 derniers jours
--keep-weekly   4   → 4 dernières semaines
--keep-monthly 12   → 12 derniers mois
```

### Sécurisation (Étape 3)

- **Chiffrement** : Restic chiffre toutes les données avant stockage (clé AES-256 dérivée
  de `RESTIC_PASSWORD` via scrypt). Même en cas d'accès physique au volume, les données
  restent illisibles.
- **Réseau isolé** : le conteneur `backup` est sur le réseau `backupnet`, inaccessible
  depuis Internet ou depuis les serveurs web.
- **Principe de moindre privilège** : seul le conteneur `backup` accède au dépôt Restic.
  La variable `RESTIC_PASSWORD` n'est pas présente dans les autres conteneurs.
- **En production** : utiliser Docker Secrets ou HashiCorp Vault pour ne jamais exposer
  les mots de passe en clair dans `docker-compose.yml`.

---

## 3. Mécanisme de résilience

### Approche choisie : Load Balancer Nginx

Un reverse proxy Nginx répartit les requêtes entre `web1` et `web2` en **round-robin**.

**Configuration clé :**
```nginx
upstream web_backend {
    server web1:80 max_fails=3 fail_timeout=30s;
    server web2:80 max_fails=3 fail_timeout=30s;
}
```

- `max_fails=3` : après 3 échecs consécutifs, le serveur est marqué indisponible
- `fail_timeout=30s` : durée de la mise en quarantaine avant nouvelle tentative
- `proxy_next_upstream` : redirection transparente vers le serveur sain en cas d'erreur

**Avantage** : le service reste disponible si l'un des deux serveurs web tombe, sans
interruption perceptible pour l'utilisateur.

---

## 4. Résultats des tests de panne et de restauration

### Scénario 1 – Arrêt de web1

| Métrique         | Valeur observée     |
|------------------|---------------------|
| Interruption     | **< 1 seconde**     |
| RTO              | ~1–2 secondes (basculement LB automatique) |
| Impact utilisateur | Aucun (web2 prend le relais) |

### Scénario 2 – Arrêt de la base de données

| Métrique         | Valeur observée       |
|------------------|-----------------------|
| RTO (db)         | ~8–12 secondes (redémarrage PostgreSQL) |
| RPO              | ≤ 30 minutes (fréquence sauvegarde DB) |
| Impact pages web | Nul (pages statiques toujours disponibles) |

### Scénario 3 – Arrêt du load balancer (SPOF identifié)

| Métrique         | Valeur observée     |
|------------------|---------------------|
| Interruption     | **Totale**          |
| RTO              | ~3–5 secondes (redémarrage conteneur) |

### Scénario 4 – Restauration complète

| Métrique              | Valeur observée |
|-----------------------|-----------------|
| Durée restauration DB | ~5–15 secondes  |
| Intégrité données     | Vérifiée (checksum Restic) |
| Procédure             | `restic restore latest --target /restore/` |

La restauration depuis Restic est simple et rapide. Le dump SQL restauré peut être
réinjecté dans PostgreSQL via `psql < dump.sql`.

---

## 5. Propositions d'amélioration

### Supervision & Monitoring

| Outil             | Usage                                                |
|-------------------|------------------------------------------------------|
| **Prometheus**    | Collecte de métriques (CPU, RAM, connexions, latence)|
| **Grafana**       | Dashboards visuels temps réel                        |
| **Alertmanager**  | Alertes email/Slack sur seuils critiques             |
| **Loki**          | Agrégation et indexation des logs conteneurs         |
| **cAdvisor**      | Métriques Docker exposées pour Prometheus            |

Exemple de métriques critiques à superviser :
- Taux de disponibilité (`uptime`) du load balancer
- Nombre de connexions actives PostgreSQL
- Taille et âge des snapshots Restic
- Espace disque du volume `backup_repo`

### Haute disponibilité du Load Balancer

Pour éliminer le SPOF du load balancer :
```
VIP (IP virtuelle Keepalived)
        │
   ┌────┴────┐
  LB1       LB2   ← Keepalived VRRP (actif/passif)
(Nginx)   (Nginx)
```
Si LB1 tombe, Keepalived bascule la VIP vers LB2 en quelques secondes.

### Réplication PostgreSQL

Pour éliminer le SPOF de la base de données :
- **PostgreSQL Streaming Replication** : un primaire + un ou plusieurs réplicas en lecture
- **Patroni** : gestionnaire de haute disponibilité pour PostgreSQL (failover automatique)
- **pgBouncer** : pooler de connexions pour réduire la charge sur PostgreSQL

### Sécurité renforcée

- **Docker Secrets** : remplacer les variables d'environnement en clair
- **Réseau TLS** : chiffrer les communications inter-conteneurs (mTLS via Traefik)
- **Scan d'images** : Trivy ou Snyk dans la CI/CD pour détecter les vulnérabilités
- **Rootless containers** : exécuter les conteneurs sans privilèges root

### Automatisation & CI/CD

- **Pipeline GitHub Actions / GitLab CI** : build, test, déploiement automatisé
- **Infrastructure as Code** : migrer vers Terraform + Ansible pour la reproductibilité
- **Tests de panne automatisés** : intégrer `simulate_failure.sh` dans la suite de tests
- **Rotation automatique des sauvegardes** : alertes si aucun snapshot récent

### Observabilité des sauvegardes

```bash
# Exemple d'alerte si aucun snapshot Restic depuis 2h
LAST_SNAP=$(restic snapshots --last 1 --json | jq -r '.[0].time')
AGE_MINUTES=$(( ($(date +%s) - $(date -d "$LAST_SNAP" +%s)) / 60 ))
[ $AGE_MINUTES -gt 120 ] && send_alert "ALERTE: Aucune sauvegarde depuis ${AGE_MINUTES}min"
```