#!/usr/bin/env bash
# Generates the htpasswd file (apr1/MD5 hashes) used by Nginx Basic Auth
# on the protected area (Module 3). Only hashes are written, and the output
# in auth/out/ is not versioned.
# Usage: ./auth/gen-htpasswd.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

# shellcheck source=users.env
source users.env

out_dir="out"
mkdir -p "$out_dir"

{
    for i in 1 2; do
        user_var="LAB_USER_$i"
        pass_var="LAB_PASS_$i"
        hash="$(printf '%s' "${!pass_var}" | openssl passwd -apr1 -stdin)"
        printf '%s:%s\n' "${!user_var}" "$hash"
    done
} > "$out_dir/htpasswd"

# Hashes only; the Nginx worker (non-root) must be able to read the file.
chmod 644 "$out_dir/htpasswd"

echo "htpasswd generated in auth/$out_dir/ for users: $LAB_USER_1, $LAB_USER_2"
