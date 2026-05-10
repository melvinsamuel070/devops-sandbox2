#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ENV_DIR="$ROOT_DIR/envs"
LOG_FILE="$ROOT_DIR/logs/cleanup.log"
LOCK_FILE="/tmp/devops_sandbox_cleanup.lock"

mkdir -p "$ROOT_DIR/logs"

echo "[CLEANUP] Daemon starting..." >> "$LOG_FILE"

# -----------------------------
# PREVENT MULTIPLE RUNS
# -----------------------------
if [ -f "$LOCK_FILE" ]; then
    echo "[CLEANUP] Already running. Exiting." >> "$LOG_FILE"
    exit 1
fi

echo $$ > "$LOCK_FILE"

trap "rm -f $LOCK_FILE" EXIT

# -----------------------------
# MAIN LOOP
# -----------------------------
while true; do

    echo "[CLEANUP] Scan cycle started at $(date)" >> "$LOG_FILE"

    for file in "$ENV_DIR"/*.json; do
        [ -e "$file" ] || continue

        ENV_ID=$(jq -r '.id' "$file")
        CREATED_AT=$(jq -r '.created_at' "$file")
        TTL=$(jq -r '.ttl' "$file")

        NOW=$(date +%s)
        EXPIRY=$((CREATED_AT + TTL))

        # -----------------------------
        # CHECK EXPIRY
        # -----------------------------
        if [ "$NOW" -ge "$EXPIRY" ]; then

            echo "[CLEANUP] Expired env detected: $ENV_ID" >> "$LOG_FILE"

            # safe destroy call
            if [ -f "$ROOT_DIR/platform/destroy_env.sh" ]; then
                "$ROOT_DIR/platform/destroy_env.sh" "$ENV_ID" >> "$LOG_FILE" 2>&1
            else
                echo "[CLEANUP] destroy_env.sh not found!" >> "$LOG_FILE"
            fi

            echo "[CLEANUP] Destroyed: $ENV_ID" >> "$LOG_FILE"
        fi

    done

    echo "[CLEANUP] Cycle complete. Sleeping..." >> "$LOG_FILE"

    sleep 60

done