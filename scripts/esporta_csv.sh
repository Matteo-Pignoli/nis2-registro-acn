#!/usr/bin/env bash
# Esporta i documenti CSV del profilo ACN di un'organizzazione.
#   scripts/esporta_csv.sh <database> <codice_fiscale> [cartella] [data_riferimento AAAA-MM-GG]
set -euo pipefail
RADICE="$(cd "$(dirname "$0")/.." && pwd)"
DB="${1:?database}"; CF="${2:?codice fiscale}"; DIR="${3:-./export}"; RIF="${4:-$(date +%F)}"
mkdir -p "$DIR"
psql -d "$DB" -q -v cf="$CF" -v dir="$DIR" -v data_rif="$RIF" -f "$RADICE/sql/query/05_esporta_csv.sql"
