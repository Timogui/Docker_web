#!/bin/bash

set -e

export RESTIC_REPOSITORY="/backup/repo"

echo "[$(date '+%F %T')] === Vérification intégrité du dépôt ==="

restic check --read-data-subset=5% 2>&1

EXIT_CODE=$?
if [ $EXIT_CODE -eq 0 ]; then
    echo "[$(date '+%F %T')] ✓ Intégrité du dépôt vérifiée"
else
    echo "[$(date '+%F %T')] ✗ ALERTE : Problème d'intégrité détecté !"
fi

echo ""
echo "=== Snapshots disponibles ==="
restic snapshots