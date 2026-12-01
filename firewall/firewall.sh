#!/usr/bin/env bash
set -euo pipefail

nft -f - <<'RULES'
flush ruleset
table ip nat {
  chain prerouting {
    type nat hook prerouting priority dstnat; policy accept;
    ip saddr 10.10.1.0/24 ip daddr 10.10.1.254 tcp dport { 80, 443 } dnat to 10.10.2.10
  }
  chain postrouting {
    type nat hook postrouting priority srcnat; policy accept;
    ip saddr 10.10.1.0/24 ip daddr 10.10.2.10 tcp dport { 80, 443 } snat to 10.10.2.254
  }
}
table inet filter {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    iifname "lo" accept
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
