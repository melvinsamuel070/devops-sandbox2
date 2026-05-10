import os
import time
import json
import requests
from requests.exceptions import RequestException, Timeout, ConnectionError

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ENV_DIR = os.path.join(ROOT, "envs")
LOG_DIR = os.path.join(ROOT, "logs")

POLL_INTERVAL = 30
TIMEOUT = 3

print("[MONITOR] Starting poller...")


def get_envs():
    if not os.path.exists(ENV_DIR):
        return []

    envs = []

    for f in os.listdir(ENV_DIR):
        if f.endswith(".json"):
            try:
                with open(os.path.join(ENV_DIR, f), "r") as file:
                    envs.append(json.load(file))
            except:
                continue

    return envs


def check_health(env):
    env_id = env["id"]
    url = f"http://localhost/{env_id}/health"

    log_dir = os.path.join(LOG_DIR, env_id)
    os.makedirs(log_dir, exist_ok=True)
    log_file = os.path.join(log_dir, "health.log")

    try:
        start = time.time()
        r = requests.get(url, timeout=TIMEOUT)
        latency = round(time.time() - start, 4)

        with open(log_file, "a") as log:
            log.write(f"{time.time()},{r.status_code},{latency}\n")

        print(f"[OK] {env_id} latency={latency}s")
        return False  # NOT failed

    except (Timeout, ConnectionError, RequestException):
        with open(log_file, "a") as log:
            log.write(f"{time.time()},500,0,error\n")

        print(f"[FAIL] {env_id}")
        return True  # failed


def update_status(env, failed):
    file_path = os.path.join(ENV_DIR, f"{env['id']}.json")

    if not os.path.exists(file_path):
        return

    try:
        with open(file_path, "r") as f:
            data = json.load(f)

        old = data.get("status", "unknown")

        # CLEAN STATE MACHINE
        if failed:
            new = "degraded"
        else:
            new = "active"

        if old == new:
            return

        data["status"] = new

        tmp = file_path + ".tmp"
        with open(tmp, "w") as f:
            json.dump(data, f, indent=2)

        os.replace(tmp, file_path)

        print(f"[SYNC] {env['id']} {old} → {new}")

    except Exception as e:
        print(f"[MONITOR] update failed: {e}")


while True:
    print("\n[MONITOR] cycle")

    envs = get_envs()
    print(f"[MONITOR] envs={len(envs)}")

    for env in envs:
        failed = check_health(env)
        update_status(env, failed)

    time.sleep(POLL_INTERVAL)