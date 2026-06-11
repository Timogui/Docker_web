#!/bin/bash

set -e

REPO="/backup/repo"
export RESTIC_REPOSITORY="$REPO"

echo "[$(date '+%F %T')] === Démarrage du serveur de sauvegarde ==="

if ! restic snapshots > /dev/null 2>&1; then
    echo "[$(date '+%F %T')] Initialisation du dépôt Restic chiffré..."
    restic init
    echo "[$(date '+%F %T')] Dépôt initialisé avec succès."
else
    echo "[$(date '+%F %T')] Dépôt Restic existant détecté."
fi

echo "[$(date '+%F %T')] Configuration des tâches cron..."
cat > /etc/crontabs/root << 'CRON'
# ─── Sauvegardes Restic ───────────────────────────────────────────
# Sauvegarde complète toutes les heures (*/1 en prod → adapter selon RPO)
0 * * * * /backup/scripts/backup_full.sh >> /var/log/backup.log 2>&1

# Sauvegarde de la base de données toutes les 30 min
*/30 * * * * /backup/scripts/backup_db.sh >> /var/log/backup_db.log 2>&1

# Nettoyage des anciennes sauvegardes (politique de rétention) : chaque nuit à 2h
0 2 * * * /backup/scripts/cleanup.sh >> /var/log/backup_cleanup.log 2>&1

# Vérification de l'intégrité du dépôt chaque dimanche à 3h
0 3 * * 0 /backup/scripts/verify.sh >> /var/log/backup_verify.log 2>&1
CRON

echo "[$(date '+%F %T')] Tâches cron installées :"
crontab -l

echo "[$(date '+%F %T')] Exécution de la sauvegarde initiale..."
/backup/scripts/backup_full.sh
/backup/scripts/backup_db.sh

echo "[$(date '+%F %T')] Démarrage du démon cron..."
echo "[$(date '+%F %T')] Cron démarré, en attente..."
crond -f -l 6 &
CRON_PID=$!
wait $CRON_PID