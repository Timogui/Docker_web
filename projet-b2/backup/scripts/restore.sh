#!/bin/bash

export RESTIC_REPOSITORY="/backup/repo"

SNAPSHOT=${1:-latest}
TARGET=${2:-/restore}

echo "=============================================="
echo " RESTAURATION RESTIC"
echo "=============================================="
echo " Snapshot : $SNAPSHOT"
echo " Destination : $TARGET"
echo "=============================================="
echo ""
echo "=== Snapshots disponibles ==="
restic snapshots
echo ""

read -p "Confirmer la restauration du snapshot '$SNAPSHOT' vers '$TARGET' ? [y/N] " CONFIRM
if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
    echo "Restauration annulée."
    exit 0
fi

mkdir -p "$TARGET"

echo "[$(date '+%F %T')] Début de la restauration..."
restic restore "$SNAPSHOT" \
    --target "$TARGET" \
    2>&1

EXIT_CODE=$?
if [ $EXIT_CODE -eq 0 ]; then
    echo "[$(date '+%F %T')] ✓ Restauration terminée avec succès dans : $TARGET"
    echo ""
    echo "Contenu restauré :"
    ls -lah "$TARGET"
else
    echo "[$(date '+%F %T')] ✗ ERREUR lors de la restauration (code: $EXIT_CODE)"
    exit $EXIT_CODE
fi