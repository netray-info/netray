#!/usr/bin/env bash
# quick-netray Phase 3 (C3): a delta editing specs/rules/workflow-rules.md, named by no Rust test,
# runs only `just test-repo`; contrast: specs/sdd/v2.md, named by netray-web integration tests,
# selects a `cargo test -p netray-web --test it` line.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

# ---- C3: specs/rules/workflow-rules.md only ------------------------------------------------
reset_case
echo "edit" >> specs/rules/workflow-rules.md
run_hq "$base"
expect_rc C3 0
[ "$(cat "$HQ_JUST_LOG")" = "just test-repo" ] \
    || fail C3 "just calls were '$(tr '\n' ';' < "$HQ_JUST_LOG")', expected only 'just test-repo'"
[ ! -s "$HQ_CARGO_LOG" ] || fail C3 "cargo ran: $(cat "$HQ_CARGO_LOG")"

# ---- contrast: specs/sdd/v2.md is read by netray-web tests ---------------------------------
reset_case
echo "edit" >> specs/sdd/v2.md
run_hq "$base"
expect_rc C3 0
grep -q -- '^cargo test.* -p netray-web.* --test it' "$HQ_CARGO_LOG" \
    || fail C3 "contrast: no 'cargo test -p netray-web --test it' line in cargo log: $(cat "$HQ_CARGO_LOG")"

hq_finish "harness-quick phase 3 C3"
