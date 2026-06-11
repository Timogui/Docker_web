#!/bin/bash

set -e

export RESTIC_REPOSITORY="/backup/repo"

echo "[$(date '+%F %T')] === Nettoyage des anciennes sauvegardes ==="

restic forget \
    --keep-last    24  \
    --keep-daily    7  \
    --keep-weekly   4  \
    --keep-monthly 12  \
    --prune \
    2>&1

echo "[$(date '+%F %T')] ✓ Nettoyage terminé"

echo "[$(date '+%F %T')] Statistiques du dépôt :"
restic stats