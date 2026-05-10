#!/bin/bash

set -e

ENV_ID=""
MODE=""

# -----------------------------
# Parse arguments
# -----------------------------
while [[ $# -gt 0 ]]; do
    case $1 in
        --env)
            ENV_ID="$2"
            shift 2
            ;;
        --mode)
            MODE="$2"
            shift 2
            ;;
        *)
            echo "Unknown argument: $1"
            exit 1
            ;;
    esac
done

# -----------------------------
# Validation
# -----------------------------
if [[ -z "$ENV_ID" || -z "$MODE" ]]; then
    echo "Usage: ./simulate_outage.sh --env ENV_ID --mode MODE"
    exit 1
fi

CONTAINER_NAME="${ENV_ID}_app"
# Note: In your create_env.sh, you use per-env networks. 
# We fetch the specific network name from the container metadata.
NETWORK_NAME="${ENV_ID}_net"

# -----------------------------
# Safety Guard (Requirement #6)
# -----------------------------
# Never run simulation against the platform's core infrastructure
if [[ "$ENV_ID" == "sandbox-nginx" || "$ENV_ID" == "sandbox-api" || "$ENV_ID" == "sandbox-network-init" ]]; then
    echo "❌ Refusing to simulate outage on system container: $ENV_ID"
    exit 1
fi

# -----------------------------
# Ensure container exists
# -----------------------------
if ! docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo "❌ [ERROR] Container not found: $CONTAINER_NAME"
    exit 1
fi

# -----------------------------
# Helpers
# -----------------------------
is_paused() {
    docker inspect -f '{{.State.Paused}}' "$CONTAINER_NAME" 2>/dev/null
}

is_connected() {
    docker inspect "$CONTAINER_NAME" \
        --format '{{json .NetworkSettings.Networks}}' | grep -q "$NETWORK_NAME"
}

# -----------------------------
# Execution Modes
# -----------------------------
case $MODE in

    crash)
        echo "🔥 [SIMULATION] Crashing container $CONTAINER_NAME..."
        docker kill "$CONTAINER_NAME" >/dev/null
        ;;

    pause)
        echo "⏸️ [SIMULATION] Pausing container $CONTAINER_NAME..."
        docker pause "$CONTAINER_NAME" >/dev/null
        ;;

    network)
        echo "🌐 [SIMULATION] Disconnecting network $NETWORK_NAME..."
        if is_connected; then
            docker network disconnect "$NETWORK_NAME" "$CONTAINER_NAME"
        else
            echo "[INFO] Container already disconnected"
        fi
        ;;

    stress)
        echo "⚡ [SIMULATION] Spiking CPU (Stress mode)..."
        # Runs a temporary container in the same pid namespace to stress the target
        docker run --rm --pid=container:"$CONTAINER_NAME" alpine sh -c "apk add --no-cache stress-ng && stress-ng --cpu 2 --timeout 30s" &
        echo "[INFO] Stress test initiated in background for 30s"
        ;;

    recover)
        echo "🛠️ [SIMULATION] Recovering container..."

        # Start container if stopped/killed
        docker start "$CONTAINER_NAME" >/dev/null 2>&1 || true

        # Unpause if it was paused
        if [[ "$(is_paused)" == "true" ]]; then
            docker unpause "$CONTAINER_NAME" >/dev/null 2>&1 || true
        fi

        # Reconnect network safely
        if ! is_connected; then
            docker network connect "$NETWORK_NAME" "$CONTAINER_NAME" >/dev/null 2>&1 || true
            # Re-bridge Nginx to the sandbox network so routing works again
            docker network connect "$NETWORK_NAME" sandbox-nginx >/dev/null 2>&1 || true
        fi

        echo "✅ [SIMULATION] Recovery complete"
        ;;

    *)
        echo "❌ Invalid mode: $MODE (Use: crash, pause, network, stress, recover)"
        exit 1
        ;;
esac

echo "🏁 [SIMULATION] Done"