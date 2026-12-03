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
#   logs_bloqueio.txt      gateway log lines produced by each blocked test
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
blocklog="$evid_dir/logs_bloqueio.txt"
drop_log=/var/log/firewall-drops.log # written by ulogd2 inside the gateway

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

# Extra, unauthorized web service started on purpose on TCP 8081.
extra_code='
from http.server import BaseHTTPRequestHandler, HTTPServer
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"extra service\n")
HTTPServer(("0.0.0.0", 8081), Handler).serve_forever()
'
fetch_code='
import sys, urllib.request
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
print(opener.open(sys.argv[1], timeout=3).status)
'

drop_lines() { in_svc gateway sh -c "cat $drop_log 2>/dev/null" | tr -d '\r'; }

# blocked <test id> <description> <log prefix> <log pattern> <service> <command...>
# Runs a connection that must fail and collects the log lines it produced.
blocked() {
    local id=$1 desc=$2 prefix=$3 pattern=$4 service=$5
    shift 5
    local start output status lines

    start=$(drop_lines | wc -l)
    output="$(in_svc "$service" "$@" 2>&1 | tr -d '\r')"
    status=$?
    sleep 1
    lines="$(drop_lines | tail -n +"$((start + 1))" |
        grep -F "$prefix: " | grep -E "$pattern")"

    say "--- [$id] $desc"
    say "\$ ($service) $*"
    say "${output:-<no output>}"
    record "[$id] connection failed" yes "$([[ $status -ne 0 ]] && echo yes || echo no)"
    record "[$id] logged with $prefix" yes "$([[ -n $lines ]] && echo yes || echo no)"

    {
        echo "=== [$id] $desc"
        echo "${lines:-<no matching log lines>}"
        echo
    } >>"$blocklog"
}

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
{
    echo "Gateway block log (ulogd2), grouped by test. Timestamps are in UTC."
    echo
} >"$blocklog"

say "Module 4 - firewall tests ($(date '+%Y-%m-%d %H:%M:%S'))"
say ""

rules=(R2 R3 R4 R6 R10)
before=()
for id in "${rules[@]}"; do
    before+=("$(counter "$id")")
done

logger="$(in_svc gateway sh -c 'cat /proc/[0-9]*/comm 2>/dev/null' | grep -qx ulogd && echo yes || echo no)"
record "block logging daemon (ulogd) running on the gateway" yes "$logger"
say ""

for port in 22 23; do
    listen server "$port"
done
"${compose[@]}" exec -d server timeout 120 python3 -c "$extra_code"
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

say "== Control: the services to be blocked are really running"
for port in 22 23; do
    record "server -> itself, TCP $port" open "$(probe server "$server_ip" "$port")"
done
record "server -> itself, extra web service on 8081" 200 \
    "$(in_svc server python3 -c "$fetch_code" "http://$server_ip:8081/" | tr -d '\r')"
say ""

say "== Blocked connections"
blocked T1 "client -> server, SSH (TCP 22)" FW-DROP-LAN 'DPT=22 ' \
    client nc -z -v -w 3 server 22
blocked T2 "client -> server, Telnet (TCP 23)" FW-DROP-LAN 'DPT=23 ' \
    client nc -z -v -w 3 server 23
blocked T3 "client -> server, extra web service (TCP 8081)" FW-DROP-LAN 'DPT=8081 ' \
    client curl -sS --noproxy '*' --max-time 3 http://server:8081/
blocked T4 "server -> gateway, TCP 22" FW-DROP-IN 'SRC=10\.10\.2\.10 .*DPT=22 ' \
    server python3 -c 'import socket,sys; s=socket.socket(); s.settimeout(3); sys.exit("no answer" if s.connect_ex(("10.10.2.254", 22)) else 0)'

# nmap exits 0 even without an answer, so ICMP is checked by its result.
start=$(drop_lines | wc -l)
ping_output="$(client nmap -sn -n -PE --send-ip "$published_ip" | tr -d '\r')"
sleep 1
ping_lines="$(drop_lines | tail -n +"$((start + 1))" |
    grep -F 'FW-DROP-ICMP: ' | grep -F 'PROTO=ICMP')"
say "--- [T5] client -> server, ICMP echo"
say "$ping_output"
record "[T5] hosts answering the ping" 0 \
    "$(printf '%s\n' "$ping_output" | sed -n 's/.*(\([0-9]*\) hosts* up).*/\1/p')"
record "[T5] logged with FW-DROP-ICMP" yes "$([[ -n $ping_lines ]] && echo yes || echo no)"
{
    echo "=== [T5] client -> server, ICMP echo"
    echo "${ping_lines:-<no matching log lines>}"
    echo
} >>"$blocklog"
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