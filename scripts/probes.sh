#!/usr/bin/env bash
# Runs the browser probes in priv/js/probe (headless Chromium) and fails when one does.
#
#     scripts/probes.sh                 # every probe
#     scripts/probes.sh manifest hub    # those two
#
# A probe serves the real catalogs from priv/js, with the recorded fixtures, out of a node_modules tree, and drives
# them with Playwright. The tree is storybook's (cd storybook && npm ci), which has Playwright and the @a2ui runtime
# the stories use; the tour probe takes Driver.js from test/js/node_modules (npm ci --prefix test/js). Chromium is
# Playwright's own unless $CHROME names another. Each probe gets a port of its own, and whatever it started is stopped
# when it ends. Screenshots go to $PROBE_SCREENSHOTS (a temporary folder by default).
set -uo pipefail

cd "$(dirname "$0")/.."
export PLAYWRIGHT_NODE_MODULES=${PLAYWRIGHT_NODE_MODULES:-$PWD/storybook/node_modules}
node_modules=${PROBE_NODE_MODULES:-$PLAYWRIGHT_NODE_MODULES}

if [ -z "${CHROME:-}" ]; then
  CHROME=$(node --input-type=module -e \
    "const {chromium} = await import('$PLAYWRIGHT_NODE_MODULES/playwright/index.mjs'); console.log(chromium.executablePath())")
fi
export CHROME

probes=${*:-$(ls priv/js/probe/*_probe.mjs | sed 's|.*/||; s|_probe.mjs||')}
port=${PROBE_PORT:-4300}
logs=$(mktemp -d)
failed=()
# The probes' screenshots go here, not over the ones committed under priv/js/probe/screenshots.
export PROBE_SCREENSHOTS=${PROBE_SCREENSHOTS:-$logs/screenshots}
mkdir -p "$PROBE_SCREENSHOTS"

for probe in $probes; do
  port=$((port + 1))
  log=$logs/$probe.log
  # A process group of its own, so the web server a probe starts goes when it does.
  setsid node "priv/js/probe/${probe}_probe.mjs" --node-modules "$node_modules" --port "$port" >"$log" 2>&1 &
  pid=$!
  wait "$pid"
  status=$?
  kill -- "-$pid" 2>/dev/null || true

  passed=$(grep -c '^ok' "$log")
  if [ $status -eq 0 ]; then
    if [ "$passed" -gt 0 ]; then echo "ok    $probe ($passed checks)"; else echo "ok    $probe"; fi
  else
    failed+=("$probe")
    echo "FAIL  $probe ($passed checks passed, exit $status)"
    grep -E '^FAIL' "$log" | sed 's/^/      /'
    grep -qE '^FAIL' "$log" || tail -20 "$log" | sed 's/^/      /'
  fi
done

rm -rf "$logs"
if [ ${#failed[@]} -gt 0 ]; then
  echo "probes failed: ${failed[*]}"
  exit 1
fi
