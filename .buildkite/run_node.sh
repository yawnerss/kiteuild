#!/usr/bin/env bash
# .buildkite/run_node.sh
set -uo pipefail

INSTANCE="${INSTANCE:-1}"
echo "Node: $(node --version) | npm: $(npm --version)"
echo "=== Instance ${INSTANCE} / 20 ==="

# Buildkite checks out the pipeline repo into /workdir.
# If this repo is new2 itself, use it. Otherwise clone new2 once.
if [ -f "package.json" ]; then
  WORKDIR="$PWD"
else
  if [ ! -d "new2" ]; then
    for i in 1 2 3; do
      if git clone https://github.com/yawnerss/new2; then
        break
      fi
      echo "clone failed (attempt $i), retrying in 5s..."
      sleep 5
    done
  fi
  WORKDIR="$PWD/new2"
fi

if [ ! -f "$WORKDIR/package.json" ]; then
  echo "!! package.json not found in $WORKDIR — aborting"
  exit 1
fi

git config --global --add safe.directory "$WORKDIR" 2>/dev/null || true
cd "$WORKDIR"

# ~5h50m of runtime; step timeout is 360 minutes, leaving buffer.
DEADLINE=$(( $(date +%s) + 21000 ))

while [ "$(date +%s)" -lt "$DEADLINE" ]; do
  echo "=== [$(date '+%Y-%m-%d %H:%M:%S')] Installing dependencies ==="
  if ! npm install axios express set-cookie-parser socks random-useragent hpack colors@1.4.0 yargs yargs/yargs; then
    echo "!! npm install failed — retrying in 10s"
    sleep 10
    continue
  fi

  echo "=== [$(date '+%Y-%m-%d %H:%M:%S')] Starting node index.js ==="
  node index.js &
  APP_PID=$!

  while kill -0 "$APP_PID" 2>/dev/null; do
    if [ "$(date +%s)" -ge "$DEADLINE" ]; then
      echo "=== Deadline reached — stopping app ==="
      kill "$APP_PID" 2>/dev/null || true
      break
    fi
    sleep 5
  done

  wait "$APP_PID" 2>/dev/null
  EXIT_CODE=$?

  REMAINING=$(( DEADLINE - $(date +%s) ))
  if [ "$REMAINING" -le 0 ]; then
    echo "=== Time's up — exiting loop ==="
    break
  fi

  echo "=== [$(date '+%Y-%m-%d %H:%M:%S')] node exited (code $EXIT_CODE). Restarting in 5s... ==="
  echo "    ($REMAINING seconds remaining before deadline)"
  sleep 5
done

echo "=== Job finished for instance ${INSTANCE} ==="