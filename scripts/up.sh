#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"
mkdir -p captures

bash "$project_root/certs/gen-certs.sh"
bash "$project_root/auth/gen-htpasswd.sh"

docker compose -f "$project_root/docker-compose.yaml" up --build -d
docker compose -f "$project_root/docker-compose.yaml" ps