#!/bin/bash

set -e

ENV_ID=$1

if [ -z "$ENV_ID" ]; then
    echo "Usage: ./destroy_env.sh <env_id>"
    exit 1
fi

echo "[DESTROY] Environment: $ENV_ID"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

CONTAINER_NAME="${ENV_ID}_app"
NGINX_CONF="$ROOT_DIR/nginx/conf.d/$ENV_ID.conf"
STATE_FILE="$ROOT_DIR/envs/$ENV_ID.json"
LOG_DIR="$ROOT_DIR/logs/$ENV_ID"

NETWORK_NAME=""

# -----------------------------
# LOAD NETWORK INFO (SAFE)
# -----------------------------
if [ -f "$STATE_FILE" ]; then
    NETWORK_NAME=$(jq -r '.network // empty' "$STATE_FILE" 2>/dev/null || true)
fi

# -----------------------------
# STOP + REMOVE CONTAINER
# -----------------------------
if docker ps -a --format '{{.Names}}' | grep -q "^$CONTAINER_NAME$"; then
    echo "[CLEANUP] Stopping container..."
    docker stop "$CONTAINER_NAME" || true

    echo "[CLEANUP] Removing container..."
    docker rm "$CONTAINER_NAME" || true
else
    echo "[CLEANUP] Container already removed"
fi

# -----------------------------
# REMOVE NETWORK (EXAM-GRADE FIX)
# -----------------------------
if [ -n "$NETWORK_NAME" ] && docker network ls --format '{{.Name}}' | grep -q "^$NETWORK_NAME$"; then
    echo "[CLEANUP] Removing network: $NETWORK_NAME"
    docker network rm "$NETWORK_NAME" || true
else
    echo "[CLEANUP] No custom network found or already removed"
fi

# -----------------------------
# REMOVE NGINX ROUTE
# -----------------------------
if [ -f "$NGINX_CONF" ]; then
    echo "[CLEANUP] Removing nginx config..."
    rm -f "$NGINX_CONF"

    echo "[NGINX] Reloading..."
    docker exec sandbox-nginx nginx -s reload || true
else
    echo "[CLEANUP] Nginx config already removed"
fi

# -----------------------------
# STOP LOG PROCESS
# -----------------------------
if [ -f "$LOG_DIR/logger.pid" ]; then
    PID=$(cat "$LOG_DIR/logger.pid")

    if ps -p "$PID" > /dev/null 2>&1; then
        echo "[LOGS] Stopping logger PID $PID"
        kill "$PID" || true
    fi

    rm -f "$LOG_DIR/logger.pid"
fi

# -----------------------------
# ARCHIVE LOGS
# -----------------------------
if [ -d "$LOG_DIR" ]; then
    echo "[LOGS] Archiving logs..."

    ARCHIVE_DIR="$ROOT_DIR/logs/archived/$ENV_ID"
    mkdir -p "$ARCHIVE_DIR"

    cp -r "$LOG_DIR/"* "$ARCHIVE_DIR/" 2>/dev/null || true
    rm -rf "$LOG_DIR"
fi

# -----------------------------
# REMOVE STATE FILE
# -----------------------------
if [ -f "$STATE_FILE" ]; then
    rm -f "$STATE_FILE"
fi

echo ""
echo "✅ Environment $ENV_ID fully destroyed"
echo "✔ Container removed"
echo "✔ Network cleaned"
echo "✔ Logs archived"
echo "✔ Nginx route removed"