#!/usr/bin/env bash
# quick-netray Phase 3 (C6): a delta that only edits crates/email/README.md selects the
# contract_golden test of netray-email, because contract_golden.rs names `crates/email`.
# A README is not a crate source edit: no closure clippy/fmt over netray-email runs.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

# ---- C6: crates/email/README.md only -------------------------------------------------------
reset_case
mkdir -p crates/email
echo "edit" >> crates/email/README.md
run_hq "$base"
expect_rc C6 0
grep -qxF "cargo test -p netray-email --test it --features testing contract_golden::" "$HQ_CARGO_LOG" \
    || fail C6 "no exact contract_golden line in cargo log: $(cat "$HQ_CARGO_LOG")"
for w in fmt clippy; do
    grep -qE "^cargo $w( |.* )-p netray-email( |$)" "$HQ_CARGO_LOG" \
        && fail C6 "cargo $w ran over netray-email: $(cat "$HQ_CARGO_LOG")"
done

hq_finish "harness-quick phase 3 C6"
