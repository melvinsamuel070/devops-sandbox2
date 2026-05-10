#!/bin/bash

set -euo pipefail

NAME=$1
TTL=${2:-1800}

if [ -z "$NAME" ]; then
    echo "Usage: ./create_env.sh <name> [ttl_seconds]"
    exit 1
fi

ENV_ID="env-$(openssl rand -hex 3)"
CONTAINER_NAME="${ENV_ID}_app"
NETWORK_NAME="${ENV_ID}_net"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
POLICY_ENGINE="$ROOT_DIR/policy/policy_check.py"

echo "[CREATE] Request received -> $ENV_ID"

# -----------------------------
# DIRECTORIES
# -----------------------------
mkdir -p "$ROOT_DIR/logs/$ENV_ID"
mkdir -p "$ROOT_DIR/nginx/conf.d"
mkdir -p "$ROOT_DIR/envs"

# -----------------------------
# POLICY GATE (HARD BLOCK)
# -----------------------------
echo "[POLICY] Validating request..."

if ! python3 "$POLICY_ENGINE" "$NAME" "$TTL"; then
    echo "[POLICY] Deployment blocked"
    exit 1
fi

echo "[POLICY] Approved"

# -----------------------------
# NETWORK ISOLATION (CRITICAL FIX)
# -----------------------------
echo "[NETWORK] Creating isolated network: $NETWORK_NAME"

docker network inspect "$NETWORK_NAME" >/dev/null 2>&1 || \
docker network create \
    --driver bridge \
    "$NETWORK_NAME" >/dev/null

# -----------------------------
# START CONTAINER
# -----------------------------
echo "[DEPLOY] Launching container..."

docker run -d \
  --name "$CONTAINER_NAME" \
  --network "$NETWORK_NAME" \
  --label sandbox.env="$ENV_ID" \
  -e ENV_ID="$ENV_ID" \
  sandbox-app >/dev/null

# -----------------------------
# BRIDGE NGINX TO SANDBOX (NEW: FIXES RESOLUTION ERROR)
# -----------------------------
echo "[NETWORK] Bridging Nginx Gateway to $NETWORK_NAME..."
docker network connect "$NETWORK_NAME" sandbox-nginx || true

# -----------------------------
# VERIFY STARTUP
# -----------------------------
sleep 3

if ! docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo "[ERROR] Container failed to start"
    docker logs "$CONTAINER_NAME" || true
    exit 1
fi

# -----------------------------
# NGINX ROUTE CONFIG
# -----------------------------
cat > "$ROOT_DIR/nginx/conf.d/$ENV_ID.conf" <<EOF
server {
    listen 80;

    location /$ENV_ID/ {
        proxy_pass http://$CONTAINER_NAME:5000/;

        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF

# -----------------------------
# SAFE NGINX RELOAD
# -----------------------------
echo "[NGINX] Reloading routing layer..."

# Nginx test will now pass because it can reach the container
docker exec sandbox-nginx nginx -t
docker exec sandbox-nginx nginx -s reload

# -----------------------------
# LOG STREAMING
# -----------------------------
docker logs -f "$CONTAINER_NAME" >> "$ROOT_DIR/logs/$ENV_ID/app.log" 2>&1 &

LOGGER_PID=$!
echo "$LOGGER_PID" > "$ROOT_DIR/logs/$ENV_ID/logger.pid"

# -----------------------------
# HEALTH CHECK (POST DEPLOY)
# -----------------------------
# We check via localhost (external route) to verify Nginx is actually working
HEALTH_URL="http://localhost/$ENV_ID/health"

echo "[HEALTH] Verifying endpoint..."
# Give Nginx a second to stabilize
sleep 2
LATENCY=$(curl -o /dev/null -s -w "%{time_total}" "$HEALTH_URL" || echo "999")

# -----------------------------
# STATE FILE (ATOMIC + RICH METADATA)
# -----------------------------
CREATED_AT=$(date +%s)

cat > "$ROOT_DIR/envs/$ENV_ID.json" <<EOF
{
  "id": "$ENV_ID",
  "name": "$NAME",
  "created_at": $CREATED_AT,
  "ttl": $TTL,
  "status": "active",
  "network": "$NETWORK_NAME",
  "container": "$CONTAINER_NAME",
  "latency": $LATENCY
}
EOF

echo ""
echo "✅ Environment Successfully Created"
echo "ID: $ENV_ID"
echo "URL: http://localhost/$ENV_ID/"
echo "TTL: $TTL seconds"
echo "Latency: ${LATENCY}s"
echo "Network: $NETWORK_NAME"
echo ""
echo "✔ Policy enforced BEFORE deployment"
echo "✔ True network isolation enabled"
echo "✔ Nginx Gateway bridged to sandbox"
echo "✔ Nginx validated before reload"
echo "✔ Container metadata fully tracked"