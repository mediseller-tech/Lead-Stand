#!/usr/bin/env bash
# Local DB test runner: scratch Postgres database + Supabase stub + migrations + tests.
#
#   supabase/tests/run.sh [dbname]
#
# Env:
#   PSQL_CMD    psql invocation that can connect as a superuser (default: psql)
#               e.g. PSQL_CMD="runuser -u postgres -- psql"
#   KEEP_DB=1   keep the scratch database afterwards (to poke at it manually)
#   MIGRATIONS_DIR=<dir>  run a modified copy of the migrations (used for mutation testing the suite)
#
# Never point this at a real Supabase project: it DROPs and re-creates the target database.
set -euo pipefail

DB="${1:-leadstand_test}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PSQL_CMD="${PSQL_CMD:-psql}"
MIG_DIR="${MIGRATIONS_DIR:-$ROOT/supabase/migrations}"   # override to test a modified copy of the migrations

case "$DB" in
  postgres|template0|template1) echo "refusing to use database '$DB'" >&2; exit 2 ;;
esac

psql_admin() { $PSQL_CMD -X -q -v ON_ERROR_STOP=1 -d postgres "$@"; }
psql_db()    { $PSQL_CMD -X -q -v ON_ERROR_STOP=1 -d "$DB" "$@"; }

echo ">> recreating scratch database: $DB"
psql_admin -c "drop database if exists \"$DB\" with (force)"
psql_admin -c "create database \"$DB\""

echo ">> supabase stub"
psql_db -f "$HERE/00_supabase_stub.sql"

echo ">> migrations (as sb_postgres, non-superuser like Supabase's postgres role)"
for f in "$MIG_DIR"/*.sql; do
  echo "   - $(basename "$f")"
  # one session per file: switch to the owner role, then run the migration
  { echo "set session authorization sb_postgres;"; cat "$f"; } | psql_db -f -
done

echo ">> tests"
for t in "$HERE"/[1-9]*.sql; do
  out="$(mktemp)"
  if psql_db -f "$t" >"$out" 2>&1; then
    echo "   - $(basename "$t"): $(grep -c 'NOTICE:  ok - ' "$out") checks passed"
    [ "${VERBOSE:-0}" = "1" ] && grep 'NOTICE:  ok - ' "$out" | sed 's/^.*NOTICE:  /       /'
    rm -f "$out"
  else
    echo "!! FAILED: $(basename "$t")"
    grep -E "ERROR|ASSERT|DETAIL|CONTEXT" "$out" | head -12
    rm -f "$out"
    exit 1
  fi
done

echo ">> migrations re-run (must be idempotent) + integrity checks again"
for f in "$MIG_DIR"/*.sql; do
  { echo "set session authorization sb_postgres;"; cat "$f"; } | psql_db -f - >/dev/null 2>&1 \
    || { echo "!! NOT IDEMPOTENT: $(basename "$f")"; { echo "set session authorization sb_postgres;"; cat "$f"; } | psql_db -f - 2>&1 | grep -E "ERROR" | head -3; exit 1; }
done
psql_db -f "$HERE/40_integrity.sql" >/dev/null 2>&1 || { echo "!! integrity checks failed after re-run"; exit 1; }

echo ">> ALL DB TESTS PASSED"
if [ "${KEEP_DB:-0}" != "1" ]; then
  psql_admin -c "drop database if exists \"$DB\" with (force)"
fi
