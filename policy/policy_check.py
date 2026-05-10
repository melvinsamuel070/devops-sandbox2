import os
import sys
import json
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ENV_DIR = os.path.join(ROOT, "envs")
POLICY_FILE = os.path.join(ROOT, "policy", "policy.json")


def fail(msg):
    print(f"[POLICY] DENIED: {msg}")
    sys.exit(1)


def ok(msg):
    print(f"[POLICY] OK: {msg}")


def load_policy():
    if not os.path.exists(POLICY_FILE):
        fail("policy.json missing")

    with open(POLICY_FILE) as f:
        return json.load(f)


def count_envs():
    if not os.path.exists(ENV_DIR):
        return 0
    return len([f for f in os.listdir(ENV_DIR) if f.endswith(".json")])


def nginx_alive():
    try:
        out = subprocess.check_output(
            ["docker", "ps", "--format", "{{.Names}}"],
            text=True
        )
        return "sandbox-nginx" in out
    except:
        return False


def main():
    if len(sys.argv) < 3:
        fail("usage: <name> <ttl>")

    name = sys.argv[1]
    ttl = int(sys.argv[2])

    policy = load_policy()

    # TTL
    if ttl > policy["max_ttl"]:
        fail("TTL too high")
    ok("TTL ok")

    # NAME
    if name.lower() in policy["blocked_names"]:
        fail("blocked name")
    ok("name ok")

    # ENV LIMIT
    if count_envs() >= policy["max_active_envs"]:
        fail("env limit reached")
    ok("env limit ok")

    # PLATFORM
    if policy.get("require_healthy_platform") and not nginx_alive():
        fail("nginx not running")
    ok("platform ok")

    print("[POLICY] PASSED")


if __name__ == "__main__":
    main()