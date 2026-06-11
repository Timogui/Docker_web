#!/bin/bash

DB_HOST="${DB_HOST:-db}"
DB_USER="${DB_USER:-appuser}"
DB_PASS="${DB_PASSWORD:-securepass123}"
DB_NAME="${DB_NAME:-appdb}"

echo "=== Test de connexion à PostgreSQL ==="
echo "Hôte   : $DB_HOST"
echo "Base   : $DB_NAME"
echo "Utilis.: $DB_USER"
echo ""

PGPASSWORD="$DB_PASS" psql \
    -h "$DB_HOST" \
    -U "$DB_USER" \
    -d "$DB_NAME" \
    -c "SELECT 'Connexion OK' AS status, COUNT(*) AS nb_produits FROM produits;" \
    2>&1

EXIT_CODE=$?
if [ $EXIT_CODE -eq 0 ]; then
    echo ""
    echo "✓ Connexion à la base de données réussie."
else
    echo ""
    echo "✗ ERREUR : impossible de se connecter à la base."
    exit $EXIT_CODE
fi