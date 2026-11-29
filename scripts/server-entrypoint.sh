#!/bin/sh
set -eu

ip route replace 10.10.1.0/24 via 10.10.2.254
exec "$@"
