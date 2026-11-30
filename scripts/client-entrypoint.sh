#!/usr/bin/env bash
set -euo pipefail

ip route replace 10.10.2.0/24 via 10.10.1.254
exec "$@"
