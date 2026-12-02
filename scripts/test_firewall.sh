#!/usr/bin/env bash
# Module 4 tests: allowed and blocked connections through the gateway firewall.
# Run from any directory with the environment up (./scripts/up.sh).
# Rule IDs match firewall/POLITICAS.md.
#
# The client reaches the server only through its published address
# (10.10.1.254). Docker drops packets sent from the LAN straight to the DMZ
# subnet before they reach the gateway, which would not test the firewall.
#
# Blocked ports get a temporary listener first, so a failed connection is caused
# by the firewall and not by a missing service.
#
# Evidence written to evidencias/modulo4/:
#   firewall_testes.txt    each scenario, its result and verdict
#   firewall_captura.txt   packets seen by the gateway for a blocked connection
#   firewall_regras.txt    ruleset with packet counters after the tests
set -uo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

# The authenticated area is checked only if the authentication module exists.
has_auth=no
if [[ -f auth/users.env ]]; then
    # shellcheck source=../auth/users.env
    source auth/users.env
    has_auth=yes
fi

compose=(docker compose -f docker-compose.yaml)
evid_dir="evidencias/modulo4"
results="$evid_dir/firewall_testes.txt"
capture="$evid_dir/firewall_captura.txt"
ruleset="$evid_dir/firewall_regras.txt"

server_ip=10.10.2.10
published_ip=10.10.1.254 # what "server" resolves to on the client
gateway_dmz_ip=10.10.2.254

pass=0
fail=0

say() { printf '%s\n' "$*" | tee -a "$results"; }
in_svc() { "${compose[@]}" exec -T "$@"; }
client() { in_svc client "$@"; }

# record <description> <expected> <got>
record() {
    local verdict
    if [[ $2 == "$3" ]]; then
        verdict=PASS
        pass=$((pass + 1))
    else
        verdict=FAIL
        fail=$((fail + 1))
    fi
    say "$verdict | $1 | expected: $2 | got: ${3:-no result}"
}

# TCP probe: prints open, refused (reached, nothing listening) or timeout
# (silently dropped).
probe_code='
import socket, sys
try:
    socket.create_connection((sys.argv[1], int(sys.argv[2])), timeout=3).close()
    print("open")
except ConnectionRefusedError:
    print("refused")
except TimeoutError:
    print("timeout")
except OSError as error:
    print("error:", error)
'
probe() { in_svc "$1" python3 -c "$probe_code" "$2" "$3" | tr -d '\r'; }

# Temporary listener that only accepts and closes; it exits after 120 s.
listener_code='
import socket, sys
server = socket.create_server(("0.0.0.0", int(sys.argv[1])))
while True:
    server.accept()[0].close()
'
listen() { "${compose[@]}" exec -d "$1" timeout 120 python3 -c "$listener_code" "$2"; }

# Packet counter of the rule with the given ID.
counter() {
    in_svc gateway nft list ruleset |
        grep -F "comment \"$1\"" |
        sed -n 's/.*counter packets \([0-9]*\).*/\1/p'
}

# http_status <curl args...>
http_status() {
    client curl -s -o /dev/null --noproxy '*' --max-time 5 \
        --cacert /certs/ca.crt -w '%{http_code}' "$@"
}

if ! client true >/dev/null 2>&1; then
    echo "Client container is not running. Start the environment with ./scripts/up.sh" >&2
    exit 2
fi

mkdir -p "$evid_dir"
: > "$results"

say "Module 4 - firewall tests ($(date '+%Y-%m-%d %H:%M:%S'))"
say ""

rules=(R2 R3 R4 R6 R10)
before=()
for id in "${rules[@]}"; do
    before+=("$(counter "$id")")
done

for port in 22 23 8081; do
    listen server "$port"
done
sleep 2

say "== Allowed connections (client -> server)"
for proto in http https; do
    record "$proto: public page" 200 "$(http_status "$proto://server/")"
    record "$proto: /login form POST" 200 \
        "$(http_status -d 'username=aluno&password=senha123' "$proto://server/login")"
    if [[ $has_auth == yes ]]; then
        record "$proto: /admin without credentials" 401 "$(http_status "$proto://server/admin/")"
        record "$proto: /admin with credentials" 200 \
            "$(http_status -u "$LAB_USER_1:$LAB_PASS_1" "$proto://server/admin/")"
    else
        say "SKIP | $proto: /admin (auth/users.env not found)"
    fi
done
say ""

say "== Control: the services to be blocked are really listening"
for port in 22 23 8081; do
    record "server -> itself, TCP $port" open "$(probe server "$server_ip" "$port")"
done
say ""

say "== Blocked connections"
for port in 22 23 8081; do
    record "client -> server, TCP $port (R6)" timeout "$(probe client "$published_ip" "$port")"
done
record "server -> gateway, TCP 22 (R10)" timeout "$(probe server "$gateway_dmz_ip" 22)"

ping_result="$(client nmap -sn -n -PE --send-ip "$published_ip" |
    sed -n 's/.*(\([0-9]*\) hosts* up).*/\1/p')"
record "client -> server, ICMP echo: hosts answering (R4)" 0 "$ping_result"
say ""

say "== Port scan from the client"
scan="$(client nmap -Pn -n -p 22,23,80,443,8081 "$published_ip" | tr -d '\r')"
say "$scan"
for expected in '22 filtered' '23 filtered' '80 open' '443 open' '8081 filtered'; do
    read -r port state <<<"$expected"
    got="$(printf '%s\n' "$scan" | awk -v p="$port/tcp" '$1 == p {print $2}')"
    record "scan: TCP $port" "$state" "$got"
done
say ""

# A blocked packet enters the gateway ("In") and never leaves it ("Out").
say "== Traffic of a blocked connection (client -> server, TCP 23)"
"${compose[@]}" exec -T monitor timeout 8 tcpdump -i any -nn -l 'tcp port 23' \
    >"$capture" 2>/dev/null &
capture_pid=$!
sleep 2
probe client "$published_ip" 23 >/dev/null
wait "$capture_pid" 2>/dev/null || true
say "$(cat "$capture")"
seen_in="$(grep -c ' In ' "$capture")"
seen_out="$(grep -c ' Out ' "$capture")"
record "packets entered the gateway" yes "$([[ $seen_in -gt 0 ]] && echo yes || echo no)"
record "packets forwarded to the DMZ" 0 "$seen_out"
say ""

say "== Rule counters (packets before -> after)"
for i in "${!rules[@]}"; do
    id=${rules[$i]}
    after="$(counter "$id")"
    say "$id: ${before[$i]:-?} -> ${after:-?}"
    record "$id counted packets" yes \
        "$([[ ${after:-0} -gt ${before[$i]:-0} ]] && echo yes || echo no)"
done
say ""

in_svc gateway nft list ruleset >"$ruleset"

say "Summary: $pass passed, $fail failed"
echo "Evidence: $evid_dir/"

[[ $fail -eq 0 ]]