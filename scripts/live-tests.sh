#!/usr/bin/env bash
# The tests over a LiveView connection, in a Chromium, with the records in Postgres (test/live). They are not part of
# `mix test`. The Postgres is a new one in a temporary directory, with no port, and is gone afterwards, so that no other
# database can be meant.
#
#     scripts/live-tests.sh            all of them
#     scripts/live-tests.sh FILE:LINE  as for `mix test`
#
# Needs initdb and postgres (16 or later) on PATH or in PG_BIN, and `npm ci` in storybook/.
set -euo pipefail
cd "$(dirname "$0")/.."

bin="${PG_BIN:-$(dirname "$(command -v initdb)")}"
dir="$(mktemp -d /tmp/a2ui-live.XXXXXX)"
server=""
finish() {
  if [ -n "$server" ]; then
    kill -INT "$server" 2>/dev/null || true
    wait "$server" 2>/dev/null || true
  fi
  rm -rf "$dir"
}
trap finish EXIT

"$bin/initdb" -D "$dir/data" -U live -A trust --no-sync > "$dir/initdb.log"
"$bin/postgres" -D "$dir/data" -k "$dir" -c listen_addresses= -c fsync=off > "$dir/postgres.log" 2>&1 &
server=$!
for _ in $(seq 100); do
  [ -S "$dir/.s.PGSQL.5432" ] && "$bin/psql" -h "$dir" -U live -d postgres -qc "select 1" > /dev/null 2>&1 && break
  kill -0 "$server" || { cat "$dir/postgres.log"; exit 1; }
  sleep 0.1
done
echo "Postgres of these tests: $dir (socket), pid $server"

node storybook/live/build.js
[ $# -gt 0 ] || set -- test/live
ASH_A2UI_LIVE_SOCKET_DIR="$dir" MIX_ENV=test mix test "$@"
