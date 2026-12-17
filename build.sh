#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "$0")"

DB_NAME="${1:-cmpe351_event_ticketing}"

psql -v ON_ERROR_STOP=1 -d "$DB_NAME" \
    -f sql/00_reset.sql \
    -f sql/01_schema.sql \
    -f sql/06_seed.sql \
    -f sql/02_functions.sql \
    -f sql/03_triggers.sql \
    -f sql/04_views.sql \
    -f sql/07_indexes.sql \
    -f sql/05_security.sql \
    -f sql/10_queries.sql \
    -f sql/20_tests.sql \
    -f sql/22_move_tests.sql \
    -f sql/21_security_tests.sql

echo "Database build completed successfully."
