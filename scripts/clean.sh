#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

docker compose -f "$project_root/docker-compose.yaml" down --volumes --remove-orphans
rm -rf -- "$project_root/captures" "$project_root/certs/out" "$project_root/auth/out"