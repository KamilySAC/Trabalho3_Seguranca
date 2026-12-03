#!/usr/bin/env bash
# Module 3 tests: message integrity with HMAC-SHA256.
# Run from any directory. Docker is not required (needs python3 and openssl).
#
# Scenarios:
#   1  intact message, original tag                  -> accepted
#   2  one character changed, original tag           -> rejected
#   3a plain SHA-256, attacker recomputes the hash   -> accepted (the weakness)
#   3b HMAC, attacker recomputes it with a wrong key -> rejected
#
# Evidence written to evidencias/modulo3/:
#   hmac_antes.txt    verification before the message is altered (scenario 1)
#   hmac_depois.txt   verification after the alteration (scenarios 2 and 3)
set -uo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

# shellcheck source=../auth/hmac.env
source auth/hmac.env

evid_dir="evidencias/modulo3"
before="$evid_dir/hmac_antes.txt"
after="$evid_dir/hmac_depois.txt"

original='transfer=100;to=bob'
altered='transfer=900;to=bob'

pass=0
fail=0
out="$before"

say() { printf '%s\n' "$*" | tee -a "$out"; }
hmac_tool() { python3 scripts/hmac_demo.py "$@"; }
sha256() { printf '%s' "$1" | openssl dgst -sha256 | awk '{print $NF}'; }

# Receiver that protects integrity with a plain hash: <message> <hash>
verify_sha256() {
    if [[ "$(sha256 "$1")" == "$2" ]]; then
        echo "OK: hash matches, message accepted"
    else
        echo "FAIL: hash does not match"
        return 1
    fi
}

# check <expected exit status> <actual exit status> <output>
check() {
    local expected=$1 got=$2 output=$3 verdict
    if [[ $got -eq $expected ]]; then
        verdict=PASS
        pass=$((pass + 1))
    else
        verdict=FAIL
        fail=$((fail + 1))
    fi
    say "output  : $output"
    say "expected exit: $expected | got: $got | $verdict"
    say ""
}

mkdir -p "$evid_dir"
: > "$before"
: > "$after"

tag="$(hmac_tool generate "$original")" || exit 2

say "Module 3 - HMAC integrity, before altering the message ($(date '+%Y-%m-%d %H:%M:%S'))"
say ""
say "=== [1] Intact message"
say "message : $original"
say "HMAC    : $tag"
say "\$ hmac_demo.py verify '$original' <HMAC>"
output="$(hmac_tool verify "$original" "$tag")"
check 0 $? "$output"

out="$after"
say "Module 3 - HMAC integrity, after altering the message ($(date '+%Y-%m-%d %H:%M:%S'))"
say ""
say "=== [2] One character changed, original HMAC kept"
say "original: $original"
say "altered : $altered"
say "HMAC    : $tag"
say "\$ hmac_demo.py verify '$altered' <HMAC>"
output="$(hmac_tool verify "$altered" "$tag")"
check 1 $? "$output"

# The attacker replaces both the message and its hash. The receiver can only
# recompute SHA-256 over what arrived, so the forgery goes unnoticed.
say "=== [3a] Plain SHA-256 (no key): attacker recomputes the hash"
forged_hash="$(sha256 "$altered")"
say "original SHA-256: $(sha256 "$original")"
say "forged SHA-256  : $forged_hash"
output="$(verify_sha256 "$altered" "$forged_hash")"
check 0 $? "$output"

say "=== [3b] HMAC: attacker recomputes the tag without the real key"
forged_tag="$(LAB_HMAC_KEY='attacker-guess' hmac_tool generate "$altered")"
say "forged HMAC     : $forged_tag"
say "\$ hmac_demo.py verify '$altered' <forged HMAC>"
output="$(hmac_tool verify "$altered" "$forged_tag")"
check 1 $? "$output"

say "Summary: $pass passed, $fail failed"
echo "Evidence: $before and $after"

[[ $fail -eq 0 ]]