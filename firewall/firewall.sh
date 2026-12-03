#!/usr/bin/env bash
# Applies the gateway NAT and filtering rules (Module 4), then runs the given
# command. The rule IDs (comments) match the tables in firewall/POLITICAS.md.
# Dropped packets are sent to NFLOG group 1 and written by ulogd2 to
# /var/log/firewall-drops.log, because the plain kernel log is not visible from
# inside a container.
set -euo pipefail

nft -f - <<'RULES'
flush ruleset
table ip nat {
  chain prerouting {
    type nat hook prerouting priority dstnat; policy accept;
    # Everything the LAN sends to the server's published address is translated,
    # so the forward chain below decides what is allowed.
    ip saddr 10.10.1.0/24 ip daddr 10.10.1.254 dnat to 10.10.2.10 comment "N1"
  }
  chain postrouting {
    type nat hook postrouting priority srcnat; policy accept;
    ip saddr 10.10.1.0/24 ip daddr 10.10.2.10 tcp dport { 80, 443 } snat to 10.10.2.254 comment "N2"
  }
}
table inet filter {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related counter accept comment "R8"
    iifname "lo" counter accept comment "R9"
    log prefix "FW-DROP-IN: " group 1 counter drop comment "R10"
  }
  chain forward {
    type filter hook forward priority 0; policy drop;
    ct state established,related counter accept comment "R1"
    ip saddr 10.10.1.0/24 ip daddr 10.10.2.10 tcp dport 80 ct state new counter accept comment "R2"
    ip saddr 10.10.1.0/24 ip daddr 10.10.2.10 tcp dport 443 ct state new counter accept comment "R3"
    icmp type echo-request log prefix "FW-DROP-ICMP: " group 1 counter drop comment "R4"
    ip saddr 10.10.2.0/24 ip daddr 10.10.1.0/24 ct state new log prefix "FW-DROP-DMZ: " group 1 counter drop comment "R5"
    ip saddr 10.10.1.0/24 ip daddr 10.10.2.0/24 log prefix "FW-DROP-LAN: " group 1 counter drop comment "R6"
    log prefix "FW-DROP: " group 1 counter drop comment "R7"
  }
  chain output {
    type filter hook output priority 0; policy accept;
  }
}
RULES

# Start the logging daemon in the background.
ulogd -d -c /app/ulogd.conf

exec "$@"