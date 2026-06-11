#!/bin/bash

set -e

export RESTIC_REPOSITORY="/backup/repo"

TIMESTAMP=$(date '+%F_%H-%M-%S')
DUMP_DIR="/backup/dumps"
DUMP_FILE="${DUMP_DIR}/appdb_${TIMESTAMP}.sql.gz"

mkdir -p "$DUMP_DIR"

echo "──────────────────────────────────────────────────"
echo "[${TIMESTAMP}] Début de la sauvegarde PostgreSQL"
echo "──────────────────────────────────────────────────"

PGPASSWORD="${DB_PASSWORD}" pg_dump \
    -h "${DB_HOST:-db}" \
    -U "${DB_USER:-appuser}" \
    -d "${DB_NAME:-appdb}" \
    --no-password \
    --format=plain \
    --clean \
    --if-exists \
    | gzip > "$DUMP_FILE"

echo "[$(date '+%F %T')] Dump créé : $DUMP_FILE ($(du -sh "$DUMP_FILE" | cut -f1))"

restic backup \
    --tag "database" \
    --tag "postgresql" \
    --tag "auto" \
    --host "backup-server" \
    "$DUMP_FILE" \
    2>&1

echo "[$(date '+%F %T')] ✓ Sauvegarde DB terminée avec succès"

find "$DUMP_DIR" -name "*.sql.gz" -mmin +120 -delete
echo "[$(date '+%F %T')] Anciens dumps locaux nettoyés"