#!/usr/bin/env bash
# quick-netray Phase 2 (C8): a delta of crate Markdown only selects no crate under the closure
# rule (test-repo only, no fmt/clippy/test, no adlc-verify); the same README edited together with
# a crate source file selects cargo work for netray-dns.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

# ---- C8: crates/dns/README.md only ---------------------------------------------------------
reset_case
mkdir -p crates/dns
echo "edit" >> crates/dns/README.md
run_hq "$base"
expect_rc C8 0
expect_out C8 "harness-quick: test-repo selected: "
[ "$(cat "$HQ_JUST_LOG")" = "just test-repo" ] \
    || fail C8 "just calls were '$(tr '\n' ';' < "$HQ_JUST_LOG")', expected only 'just test-repo'"
for w in fmt clippy test; do
    grep -qE "^cargo $w( |$)" "$HQ_CARGO_LOG" && fail C8 "cargo $w ran: $(cat "$HQ_CARGO_LOG")"
done
grep -qxF "just adlc-verify" "$HQ_JUST_LOG" && fail C8 "just adlc-verify ran"

# ---- contrast: README plus a source file of the same crate ---------------------------------
reset_case
mkdir -p crates/dns/src
echo "edit" >> crates/dns/README.md
echo "// edit" >> crates/dns/src/lib.rs
run_hq "$base"
expect_rc C8 0
grep -qxF "just adlc-verify" "$HQ_JUST_LOG" && fail C8 "contrast: just adlc-verify ran for a known crate path"
grep -q -- 'clippy.* -p netray-dns ' "$HQ_CARGO_LOG" \
    || fail C8 "contrast: no clippy over netray-dns in cargo log: $(cat "$HQ_CARGO_LOG")"
grep -q -- '^cargo test.* -p netray-dns' "$HQ_CARGO_LOG" \
    || fail C8 "contrast: no cargo test over netray-dns in cargo log: $(cat "$HQ_CARGO_LOG")"

hq_finish "harness-quick phase 2 C8"
