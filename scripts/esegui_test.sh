#!/usr/bin/env bash
# Esegue la suite di test (in una transazione annullata al termine).
#   scripts/esegui_test.sh <database>
set -euo pipefail
RADICE="$(cd "$(dirname "$0")/.." && pwd)"
psql -d "${1:?database}" -f "$RADICE/sql/test/esegui_test.sql"
