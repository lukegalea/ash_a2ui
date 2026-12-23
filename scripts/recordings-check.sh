#!/usr/bin/env bash
# Fails when a recorded payload in priv/js/probe/fixtures is not what the library writes today.
#
#     scripts/recordings-check.sh            # every recorder
#     scripts/recordings-check.sh refresh    # record_refresh.exs only
#
# Each recorder (priv/js/probe/record_<name>.exs) runs in a BEAM of its own, as recording.exs says it must, and writes
# into a folder of its own ($A2UI_RECORDING_DIR). Every file it writes must be the committed fixture, byte for byte.
# A fixture no recorder writes is reported too. A recorder gives the same bytes every time (recording.exs), so a
# difference is a change in what the library writes: record again and commit the fixtures with the change.
#
# RECORDINGS_JOBS (default 1) runs that many recorders at once.
set -euo pipefail

cd "$(dirname "$0")/.."
probe=priv/js/probe
fixtures=$probe/fixtures
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

if [ $# -gt 0 ]; then
  recorders=$(for name in "$@"; do echo "$probe/record_$name.exs"; done)
else
  recorders=$(ls $probe/record_*.exs)
fi

MIX_ENV=test mix compile >/dev/null

record() {
  local file=$1 out=$2
  local name
  name=$(basename "$file" .exs)
  mkdir -p "$out/$name"
  if ! A2UI_RECORDING_DIR="$out/$name" MIX_ENV=test mix run "$file" >"$out/$name.log" 2>&1; then
    echo "FAILED  $file did not run:"
    sed 's/^/        /' "$out/$name.log" | tail -20
    return 1
  fi
}
export -f record

status=0
echo "$recorders" | xargs -P "${RECORDINGS_JOBS:-1}" -I{} bash -c 'record "$1" "$2"' _ {} "$out" || status=1

for dir in "$out"/record_*/; do
  recorder=$probe/$(basename "$dir").exs
  for written in "$dir"*; do
    [ -e "$written" ] || continue
    name=$(basename "$written")
    if [ ! -e "$fixtures/$name" ]; then
      echo "NEW     $fixtures/$name is written by $recorder but not committed"
      status=1
    elif ! cmp -s "$written" "$fixtures/$name"; then
      echo "STALE   $fixtures/$name is not what $recorder writes today"
      status=1
    fi
  done
done

if [ $# -eq 0 ]; then
  for fixture in "$fixtures"/*; do
    name=$(basename "$fixture")
    if ! ls "$out"/record_*/"$name" >/dev/null 2>&1; then
      echo "ORPHAN  $fixture is written by no recorder"
      status=1
    fi
  done
fi

if [ $status -eq 0 ]; then
  echo "recordings: every fixture is what its recorder writes today"
else
  echo
  echo "To record again: MIX_ENV=test mix run <recorder>, then commit the fixtures."
fi
exit $status
