from fastapi import FastAPI
import subprocess
import os
import json

app = FastAPI()

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

# -----------------------------
# CREATE ENV
# -----------------------------
@app.post("/envs")
def create_env(data: dict):
    name = data.get("name", "default")
    ttl = data.get("ttl", 1800)

    result = subprocess.run(
        ["bash", f"{ROOT}/platform/create_env.sh", name, str(ttl)],
        capture_output=True,
        text=True
    )

    return {
        "message": "environment created",
        "output": result.stdout
    }

# -----------------------------
# LIST ENVS
# -----------------------------
@app.get("/envs")
def list_envs():
    env_dir = os.path.join(ROOT, "envs")
    envs = []

    if os.path.exists(env_dir):
        for f in os.listdir(env_dir):
            if f.endswith(".json"):
                with open(os.path.join(env_dir, f)) as file:
                    envs.append(json.load(file))

    return envs

# -----------------------------
# DELETE ENV
# -----------------------------
@app.delete("/envs/{env_id}")
def delete_env(env_id: str):
    result = subprocess.run(
        ["bash", f"{ROOT}/platform/destroy_env.sh", env_id],
        capture_output=True,
        text=True
    )

    return {
        "message": "environment destroyed",
        "output": result.stdout
    }

# -----------------------------
# LOGS
# -----------------------------
@app.get("/envs/{env_id}/logs")
def get_logs(env_id: str):
    log_file = os.path.join(ROOT, f"logs/{env_id}/app.log")

    if not os.path.exists(log_file):
        return {"error": "logs not found"}

    with open(log_file) as f:
        lines = f.readlines()[-100:]

    return {"logs": lines}

# -----------------------------
# HEALTH
# -----------------------------
@app.get("/envs/{env_id}/health")
def get_health(env_id: str):
    log_file = os.path.join(ROOT, f"logs/{env_id}/health.log")

    if not os.path.exists(log_file):
        return {"error": "health logs not found"}

    with open(log_file) as f:
        lines = f.readlines()[-10:]

    return {"health": lines}

# -----------------------------
# OUTAGE SIMULATION
# -----------------------------
@app.post("/envs/{env_id}/outage")
def simulate_outage(env_id: str, data: dict):
    mode = data.get("mode", "crash")

    result = subprocess.run(
        ["bash", f"{ROOT}/platform/simulate_outage.sh", "--env", env_id, "--mode", mode],
        capture_output=True,
        text=True
    )

    return {
        "message": "outage triggered",
        "output": result.stdout
    }