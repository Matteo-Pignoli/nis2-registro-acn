#!/usr/bin/env bash
# =============================================================================
# Registro NIS2 / ACN - deploy.sh
# Installa lo schema e, a richiesta, il dataset simulato; poi esegue i test.
#
#   scripts/deploy.sh -d nis2                    installa schema e domini
#   scripts/deploy.sh -d nis2 --dati-test        + dataset simulato
#   scripts/deploy.sh -d nis2 --ricrea --dati-test --test
#
# Connessione: variabili standard di libpq (PGHOST, PGPORT, PGUSER, PGPASSWORD).
# =============================================================================
set -euo pipefail

RADICE="$(cd "$(dirname "$0")/.." && pwd)"
DB=""
DATI_TEST=0
RICREA=0
TEST=0

uso() {
    echo "Uso: $0 -d <database> [--dati-test] [--ricrea] [--test]"
    exit 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -d|--database) DB="$2"; shift 2 ;;
        --dati-test)   DATI_TEST=1; shift ;;
        --ricrea)      RICREA=1; shift ;;
        --test)        TEST=1; DATI_TEST=1; shift ;;
        -h|--help)     uso ;;
        *)             echo "Opzione sconosciuta: $1"; uso ;;
    esac
done
[[ -z "$DB" ]] && uso

command -v psql >/dev/null || { echo "psql non trovato"; exit 2; }
VERSIONE_SERVER=$(psql -d "$DB" -Atc "SHOW server_version_num")
if (( VERSIONE_SERVER < 140000 )); then
    echo "Serve PostgreSQL >= 14 (trovato $VERSIONE_SERVER)"; exit 2
fi

if (( RICREA )); then
    echo ">> Rimozione dello schema esistente"
    psql -d "$DB" -q -f "$RADICE/sql/99_disinstalla.sql"
fi

ARGS=(-d "$DB" -q -f "$RADICE/sql/00_installa.sql")
(( DATI_TEST )) && ARGS=(-v dati_test=1 "${ARGS[@]}")
psql "${ARGS[@]}"

if (( TEST )); then
    echo ">> Esecuzione dei test"
    psql -d "$DB" -f "$RADICE/sql/test/esegui_test.sql"
fi
echo ">> Completato"
