#!/bin/bash

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo "Active Environments:"
echo "----------------------"

for file in "$ROOT_DIR/envs/"*.json; do
    [ -e "$file" ] || continue

    id=$(jq -r '.id' "$file")
    name=$(jq -r '.name' "$file")
    status=$(jq -r '.status' "$file")
    ttl=$(jq -r '.ttl' "$file")

    echo "$id | $name | $status | TTL: $ttl"
done