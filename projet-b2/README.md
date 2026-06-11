# Projet Conteneurisation B2

Infrastructure conteneurisée avec Docker Compose, comprenant deux serveurs web Nginx,
une base de données PostgreSQL, un serveur de sauvegarde Restic chiffré et un load balancer.

## Architecture

```
Internet
    │
    ▼
┌─────────────────┐
│  Load Balancer  │  (Nginx reverse proxy, port 80)
│   :80           │
└────────┬────────┘
         │ Round-robin
    ┌────┴────┐
    ▼         ▼
┌────────┐ ┌────────┐
│ web1   │ │ web2   │  (Nginx, réseau: webnet + dbnet)
└────┬───┘ └───┬────┘
     └────┬────┘
          ▼
    ┌──────────┐
    │    db    │  (PostgreSQL 15, réseau: dbnet + backupnet)
    └────┬─────┘
         │
    ┌────▼─────┐
    │  backup  │  (Restic, réseau: backupnet)
    └──────────┘
```

## Démarrage rapide

```bash
# 1. Construire et démarrer tous les conteneurs
docker compose up -d --build

# 2. Vérifier que tout est opérationnel
docker compose ps

# 3. Tester le service web via le load balancer
curl http://localhost/
curl -I http://localhost/  # pour voir l'en-tête X-Upstream-Server

# 4. Tester la connexion web → DB (depuis web1)
docker exec web1 sh -c "apk add --no-cache postgresql-client && \
  PGPASSWORD=securepass123 psql -h db -U appuser -d appdb \
  -c 'SELECT nom, prix FROM produits LIMIT 5;'"

# 5. Vérifier les sauvegardes
docker exec backup restic snapshots
```

## Commandes utiles

```bash
# Logs en temps réel
docker compose logs -f

# Logs d'un service spécifique
docker compose logs -f backup

# Forcer une sauvegarde manuelle
docker exec backup /backup/scripts/backup_db.sh

# Lister les snapshots Restic
docker exec backup restic snapshots

# Vérifier l'intégrité du dépôt
docker exec backup /backup/scripts/verify.sh

# Restaurer le dernier snapshot
docker exec -it backup /backup/scripts/restore.sh latest /restore/

# Status Nginx LB
curl http://localhost/nginx-status

# Arrêter l'infrastructure
docker compose down

# Arrêter + supprimer les volumes
docker compose down -v
```

## Variables d'environnement

| Variable          | Défaut            | Description                    |
|-------------------|-------------------|--------------------------------|
| POSTGRES_DB       | appdb             | Nom de la base de données      |
| POSTGRES_USER     | appuser           | Utilisateur PostgreSQL         |
| POSTGRES_PASSWORD | securepass123     | Mot de passe PostgreSQL        |
| RESTIC_PASSWORD   | MyStr0ngBackupP@ss| Clé de chiffrement Restic      |