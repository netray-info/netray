#!/usr/bin/env bash
# quick-netray Phase 3 (C7): a Markdown doc whose path is named by a tests/<stem>.rs target with
# required-features = ["testing"] runs that target with --features testing. crates/email/README.md
# is named by crates/email/tests/contract_status.rs, declared with required-features = ["testing"].
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

reset_case
echo "edit" >> crates/email/README.md
run_hq "$base"
expect_rc C7 0
grep -qxF "cargo test -p netray-email --test contract_status --features testing" "$HQ_CARGO_LOG" \
    || fail C7 "no 'cargo test -p netray-email --test contract_status --features testing' in cargo log: $(tr '\n' ';' < "$HQ_CARGO_LOG")"

hq_finish "harness-quick phase 3 C7"
