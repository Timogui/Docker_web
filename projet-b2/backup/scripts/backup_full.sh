#!/bin/bash

set -e

export RESTIC_REPOSITORY="/backup/repo"

TIMESTAMP=$(date '+%F_%H-%M-%S')
SOURCES="/usr/share/nginx/html"

echo "──────────────────────────────────────────────────"
echo "[${TIMESTAMP}] Début de la sauvegarde fichiers web"
echo "──────────────────────────────────────────────────"

restic backup \
    --tag "web" \
    --tag "auto" \
    --host "backup-server" \
    /backup/web_snapshot/ \
    2>&1

EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo "[$(date '+%F %T')] ✓ Sauvegarde web terminée avec succès"
    # Afficher les derniers snapshots
    restic snapshots --tag web --last 3
else
    echo "[$(date '+%F %T')] ✗ ERREUR sauvegarde web (code: $EXIT_CODE)"
    exit $EXIT_CODE
fi