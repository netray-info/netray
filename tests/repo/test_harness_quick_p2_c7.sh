#!/usr/bin/env bash
# quick-netray Phase 2 C7: a delta that edits crates/dns/src/lib.rs tests the dns package set,
# never netray-ip (the neighbour of the netray-ip rule), and does not run adlc-verify.
# Drives the real recipe in a throwaway clone with logging `just` and `cargo` stubs.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
source tests/repo/lib/harness_quick.sh
hq_setup

reset_case
mkdir -p crates/dns/src
echo "// edit" >> crates/dns/src/lib.rs
run_hq "$base"
expect_rc C7 0

# Positive part: a cargo test ran.
grep -q '^cargo test' "$HQ_CARGO_LOG" || fail C7 "no cargo test line; cargo log: $(cat "$HQ_CARGO_LOG")"
# Negative part: netray-ip is never mentioned by a cargo line.
grep -qF 'netray-ip' "$HQ_CARGO_LOG" && fail C7 "cargo mentions netray-ip: $(cat "$HQ_CARGO_LOG")"
# adlc-verify did not run.
grep -qxF 'just adlc-verify' "$HQ_JUST_LOG" && fail C7 "just adlc-verify ran: $(cat "$HQ_JUST_LOG")"

hq_finish "harness-quick phase 2 C7"
