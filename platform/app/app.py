from flask import Flask, jsonify
import socket
import os
import time

app = Flask(__name__)

START_TIME = time.time()


# -----------------------------
# BASIC INFO ENDPOINT
# -----------------------------
@app.route("/")
def home():
    return {
        "message": "Sandbox Environment Running",
        "hostname": socket.gethostname(),
        "env_id": os.getenv("ENV_ID", "unknown"),
        "status": "ok"
    }


# -----------------------------
# HEALTH CHECK (MONITOR USE)
# -----------------------------
@app.route("/health")
def health():
    return jsonify({
        "status": "healthy",
        "checks": {
            "app": "ok",
            "uptime": round(time.time() - START_TIME, 2)
        },
        "env_id": os.getenv("ENV_ID", "unknown")
    })


# -----------------------------
# METRICS (DEVOPS OBSERVABILITY LAYER)
# -----------------------------
@app.route("/metrics")
def metrics():
    uptime = round(time.time() - START_TIME, 2)

    return jsonify({
        "env_id": os.getenv("ENV_ID", "unknown"),
        "hostname": socket.gethostname(),
        "uptime_seconds": uptime,
        "requests": {
            "status": "tracked",
            "note": "extendable for Prometheus later"
        },
        "system": {
            "status": "healthy"
        }
    })


# -----------------------------
# READINESS (OPTIONAL BUT PROFESSIONAL)
# -----------------------------
@app.route("/ready")
def ready():
    return jsonify({
        "status": "ready",
        "env_id": os.getenv("ENV_ID", "unknown")
    })


# -----------------------------
# MAIN
# -----------------------------
if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)