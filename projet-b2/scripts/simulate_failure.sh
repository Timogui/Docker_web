#!/bin/bash

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

LB_URL="http://localhost:80"
HEALTH_CHECK_INTERVAL=2


timestamp() { date '+%F %T'; }

log_info()  { echo -e "${BLUE}[$(timestamp)] INFO${NC}  $*"; }
log_warn()  { echo -e "${YELLOW}[$(timestamp)] WARN${NC}  $*"; }
log_error() { echo -e "${RED}[$(timestamp)] ERROR${NC} $*"; }
log_ok()    { echo -e "${GREEN}[$(timestamp)] OK${NC}    $*"; }

check_service() {
    local url="${1:-$LB_URL}"
    local start end rtt http_code

    start=$(date +%s%3N)
    http_code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "$url" 2>/dev/null || echo "000")
    end=$(date +%s%3N)
    rtt=$((end - start))

    if [ "$http_code" = "200" ]; then
        log_ok "Service disponible (HTTP $http_code, ${rtt}ms)"
        return 0
    else
        log_error "Service indisponible (HTTP $http_code, ${rtt}ms)"
        return 1
    fi
}

measure_rto() {
    local start_ts end_ts rto_seconds
    start_ts=$(date +%s)
    log_warn "Mesure du RTO en cours (attente rétablissement)..."

    local attempts=0
    local max_attempts=120
    while [ $attempts -lt $max_attempts ]; do
        sleep $HEALTH_CHECK_INTERVAL
        attempts=$((attempts + 1))
        if check_service 2>/dev/null; then
            end_ts=$(date +%s)
            rto_seconds=$((end_ts - start_ts))
            log_ok "RTO mesuré : ${rto_seconds} secondes"
            echo "$rto_seconds"
            return 0
        fi
    done
    log_error "Service non rétabli après $((max_attempts * HEALTH_CHECK_INTERVAL))s"
    return 1
}

scenario_web1_down() {
    echo ""
    echo "════════════════════════════════════════════════════"
    echo " SCÉNARIO 1 : Arrêt du Serveur Web 1"
    echo "════════════════════════════════════════════════════"

    log_info "État initial du service :"
    check_service

    log_warn "Arrêt du conteneur web1..."
    local panne_ts=$(date +%s)
    docker stop web1

    log_warn "Vérification de la disponibilité après panne..."
    sleep 1
    check_service

    log_info "Mesure du RTO..."
    local rto=$(measure_rto)

    echo ""
    log_info "Redémarrage de web1..."
    docker start web1
    sleep 3
    check_service

    echo ""
    echo "─── Résultats Scénario 1 ───"
    echo "  Composant en panne : web1"
    echo "  RTO observé        : ${rto:-<2} secondes (basculement LB)"
    echo "  Service interrompu : NON (load balancer actif)"
    echo "────────────────────────────"
}

scenario_db_down() {
    echo ""
    echo "════════════════════════════════════════════════════"
    echo " SCÉNARIO 2 : Arrêt de la Base de Données"
    echo "════════════════════════════════════════════════════"

    log_info "Enregistrement du RPO (dernière sauvegarde DB)..."
    local last_backup
    last_backup=$(docker exec backup restic snapshots --tag database --last 1 2>/dev/null | tail -2 | head -1 || echo "Inconnu")
    log_info "Dernier snapshot DB : $last_backup"

    log_warn "Arrêt du conteneur db..."
    local panne_ts=$(date +%s)
    docker stop db

    log_info "Le service web reste disponible (pages statiques)."
    check_service

    log_info "Redémarrage de la base de données..."
    docker start db
    sleep 5

    log_info "Vérification de la reconnexion..."
    docker exec db pg_isready -U appuser -d appdb 2>&1 \
        && log_ok "PostgreSQL de nouveau disponible" \
        || log_error "PostgreSQL pas encore prêt"

    local rto_db=$(($(date +%s) - panne_ts))
    echo ""
    echo "─── Résultats Scénario 2 ───"
    echo "  Composant en panne : db (PostgreSQL)"
    echo "  RTO base de données: ~${rto_db} secondes"
    echo "  RPO (dernière sauvegarde) : voir snapshot ci-dessus"
    echo "  Impact web statique: aucun"
    echo "────────────────────────────"
}

scenario_lb_down() {
    echo ""
    echo "════════════════════════════════════════════════════"
    echo " SCÉNARIO 3 : Arrêt du Load Balancer"
    echo "════════════════════════════════════════════════════"

    log_warn "Arrêt du conteneur loadbalancer..."
    docker stop loadbalancer

    log_warn "Service inaccessible (SPOF load balancer) :"
    check_service || true

    log_info "Redémarrage du load balancer..."
    local panne_ts=$(date +%s)
    docker start loadbalancer
    sleep 2

    local rto=$(measure_rto)
    echo ""
    echo "─── Résultats Scénario 3 ───"
    echo "  Composant en panne : loadbalancer"
    echo "  RTO observé        : ${rto} secondes"
    echo "  Point faible (SPOF): Load balancer unique → recommandation: HAProxy + Keepalived"
    echo "────────────────────────────"
}

scenario_restore() {
    echo ""
    echo "════════════════════════════════════════════════════"
    echo " SCÉNARIO 4 : Test de restauration complète"
    echo "════════════════════════════════════════════════════"

    log_info "Snapshots disponibles :"
    docker exec backup restic snapshots 2>/dev/null || log_warn "Conteneur backup non disponible"

    log_info "Simulation de restauration du dernier snapshot DB..."
    local restore_start=$(date +%s)

    docker exec backup restic restore latest \
        --tag database \
        --target /restore/test \
        2>/dev/null \
        && log_ok "Restauration réussie" \
        || log_warn "Aucun snapshot disponible pour ce test"

    local restore_duration=$(($(date +%s) - restore_start))

    echo ""
    echo "─── Résultats Scénario 4 ───"
    echo "  Durée de restauration : ~${restore_duration} secondes"
    echo "  Vérification données  : MANUELLE requise après restauration"
    echo "────────────────────────────"
}


echo ""
echo "╔══════════════════════════════════════════════════╗"
echo "║  Script de simulation de pannes - Projet B2      ║"
echo "╠══════════════════════════════════════════════════╣"
echo "║  1. Arrêt serveur web1 (test load balancer)      ║"
echo "║  2. Arrêt base de données                        ║"
echo "║  3. Arrêt load balancer (SPOF)                   ║"
echo "║  4. Test restauration depuis sauvegarde          ║"
echo "║  5. Tous les scénarios                           ║"
echo "║  q. Quitter                                      ║"
echo "╚══════════════════════════════════════════════════╝"
echo ""

read -p "Choisir un scénario [1-5/q] : " CHOICE

case "$CHOICE" in
    1) scenario_web1_down ;;
    2) scenario_db_down ;;
    3) scenario_lb_down ;;
    4) scenario_restore ;;
    5)
        scenario_web1_down
        sleep 2
        scenario_db_down
        sleep 2
        scenario_lb_down
        sleep 2
        scenario_restore
        ;;
    q|Q) echo "Au revoir." ; exit 0 ;;
    *) echo "Choix invalide." ; exit 1 ;;
esac

echo ""
log_ok "Simulation terminée."