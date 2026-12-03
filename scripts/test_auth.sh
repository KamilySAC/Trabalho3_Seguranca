#!/usr/bin/env bash
# Module 3 tests: Basic Auth on the protected area (/admin).
# Run from any directory with the environment up (./scripts/up.sh).
#
# Scenarios (repeated over HTTP and HTTPS):
#   - public route without credentials        -> 200
#   - protected route without credentials     -> 401
#   - protected route with wrong credentials  -> 401/403
#   - protected route with valid credentials  -> 200
# Plus a wire check: the Basic credential is readable in a capture of HTTP
# traffic and is not readable in a capture of HTTPS traffic.
#
# Evidence written to evidencias/modulo3/:
#   auth_testes.txt      command, HTTP response and verdict of each scenario
#   log_nginx_auth.txt   Nginx access-log lines produced by each scenario
set -uo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

# shellcheck source=../auth/users.env
source auth/users.env

compose=(docker compose -f docker-compose.yaml)
evid_dir="evidencias/modulo3"
results="$evid_dir/auth_testes.txt"
nginx_log="$evid_dir/log_nginx_auth.txt"

pass=0
fail=0

say() { printf '%s\n' "$*" | tee -a "$results"; }
run() { "${compose[@]}" exec -T client "$@"; }

# Nginx access log goes to stdout, so it is read through `compose logs`.
# The server healthcheck (wget on 127.0.0.1 every 3 s) also writes to it,
# so loopback lines are filtered out.
server_log() { "${compose[@]}" logs --no-log-prefix --no-color server 2>/dev/null; }

if ! run true >/dev/null 2>&1; then
    echo "Client container is not running. Start the environment with ./scripts/up.sh" >&2
    exit 2
fi

mkdir -p "$evid_dir"
: > "$results"
: > "$nginx_log"

# scenario <id> <description> <expected status regex> <command shown> <curl args...>
# The shown command is masked, so passwords never reach the evidence files
# (the wire check below is the one place that shows a decoded credential).
scenario() {
    local id=$1 desc=$2 expected=$3 shown=$4
    shift 4
    local before response status new_log verdict

    before=$(server_log | wc -l)
    response=$(run curl -sS -i --max-time 10 "$@" 2>&1 | tr -d '\r')
    sleep 1
    status=$(printf '%s\n' "$response" | awk 'NR==1 {print $2}')
    new_log=$(server_log | tail -n +"$((before + 1))" | grep -v '^127\.0\.0\.1' || true)

    if [[ $status =~ ^($expected)$ ]]; then
        verdict=PASS
        pass=$((pass + 1))
    else
        verdict=FAIL
        fail=$((fail + 1))
    fi

    say "=== [$id] $desc"
    say "\$ $shown"
    say "expected: $expected | got: ${status:-no response} | $verdict"
    say "--- HTTP response ---"
    say "$response"
    say ""

    {
        echo "=== [$id] $desc"
        echo "${new_log:-<no new log lines>}"
        echo
    } >> "$nginx_log"
    echo "--- Nginx log ---"
    echo "${new_log:-<no new log lines>}"
    echo
}

say "Module 3 - authentication tests ($(date '+%Y-%m-%d %H:%M:%S'))"
say "Users under test: $LAB_USER_1, $LAB_USER_2 (fictional lab credentials)"
say ""

for proto in http https; do
    base="$proto://server"
    if [[ $proto == https ]]; then
        curl_opts=(--noproxy '*' --cacert /certs/ca.crt)
        tag=S
    else
        curl_opts=(--noproxy '*')
        tag=H
    fi
    say "##################### ${proto^^} #####################"
    say ""

    scenario "$tag-1" "Public route without credentials" 200 \
        "curl -i $base/" \
        "${curl_opts[@]}" "$base/"

    scenario "$tag-2" "Protected route without credentials" 401 \
        "curl -i $base/admin/" \
        "${curl_opts[@]}" "$base/admin/"

    scenario "$tag-3" "Protected route, valid user with wrong password" '401|403' \
        "curl -i -u $LAB_USER_1:****** $base/admin/" \
        "${curl_opts[@]}" -u "$LAB_USER_1:wrong-password" "$base/admin/"

    scenario "$tag-4" "Protected route, unknown user" '401|403' \
        "curl -i -u intruder:****** $base/admin/" \
        "${curl_opts[@]}" -u "intruder:wrong-password" "$base/admin/"

    scenario "$tag-5" "Protected route, correct credentials ($LAB_USER_1)" 200 \
        "curl -i -u $LAB_USER_1:****** $base/admin/" \
        "${curl_opts[@]}" -u "$LAB_USER_1:$LAB_PASS_1" "$base/admin/"

    scenario "$tag-6" "Protected route, correct credentials ($LAB_USER_2)" 200 \
        "curl -i -u $LAB_USER_2:****** $base/admin/" \
        "${curl_opts[@]}" -u "$LAB_USER_2:$LAB_PASS_2" "$base/admin/"

    scenario "$tag-7" "Protected route without trailing slash, no credentials" 401 \
        "curl -i $base/admin" \
        "${curl_opts[@]}" "$base/admin"
done

# wire_check <id> <description> <port> <expected: visible|hidden> <curl args...>
# Captures traffic in the monitor (gateway namespace) while an authenticated
# request is made, then looks for the Authorization header in the payload.
wire_check() {
    local id=$1 desc=$2 port=$3 expect=$4
    shift 4
    local tmp found b64 decoded verdict

    tmp=$(mktemp)
    "${compose[@]}" exec -T monitor \
        timeout 8 tcpdump -i any -nn -l -s 0 -A "tcp port $port" >"$tmp" 2>/dev/null &
    local pid=$!
    sleep 2
    run curl -sS -o /dev/null --max-time 10 "$@" >/dev/null 2>&1
    sleep 1
    wait "$pid" 2>/dev/null || true

    found=$(grep -a -m1 'Authorization: Basic' "$tmp" | tr -d '\r' || true)
    rm -f "$tmp"

    say "=== [$id] $desc"
    if [[ -n $found ]]; then
        b64=${found##*Basic }
        b64=${b64%% *}
        decoded=$(printf '%s' "$b64" | base64 -d 2>/dev/null || true)
        say "captured header : Authorization: Basic $b64"
        say "base64 decoded  : $decoded"
    else
        say "no 'Authorization: Basic' header found in the captured payload"
    fi

    if { [[ $expect == visible && -n $found ]]; } || { [[ $expect == hidden && -z $found ]]; }; then
        verdict=PASS
        pass=$((pass + 1))
    else
        verdict=FAIL
        fail=$((fail + 1))
    fi
    say "expected: credential $expect on the wire | $verdict"
    say ""
}

say "##################### Credential on the wire #####################"
say ""
wire_check "W-1" "Basic Auth over HTTP (port 80): Base64 is reversible" 80 visible \
    --noproxy '*' -u "$LAB_USER_1:$LAB_PASS_1" http://server/admin/
wire_check "W-2" "Basic Auth over HTTPS (port 443): payload is encrypted" 443 hidden \
    --noproxy '*' --cacert /certs/ca.crt -u "$LAB_USER_1:$LAB_PASS_1" https://server/admin/

say "Summary: $pass passed, $fail failed"
say "Evidence: $results and $nginx_log"

[[ $fail -eq 0 ]]
