#!/bin/sh
set -eu

nft -f - <<'RULES'
flush ruleset
table inet filter {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    iifname "lo" accept
    log prefix "FW-INPUT-DROP: " counter drop
  }
  chain forward {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    ip saddr 10.10.1.0/24 ip daddr 10.10.2.10 tcp dport { 80, 443 } ct state new accept
    log prefix "FW-DROP: " counter drop
  }
  chain output {
    type filter hook output priority 0; policy accept;
  }
}
RULES

exec "$@"
