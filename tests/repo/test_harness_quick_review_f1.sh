#!/usr/bin/env bash
# quick-netray review F1: a Markdown file below a subdirectory of a workspace crate also selects that
# crate's closure, because crate tests read their fixtures by manifest-relative path the reader scan
# cannot match. crates/web/tests/fixtures/v1-site/og/ is listed exactly by tests/it/guide_og.rs.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

reset_case
mkdir -p crates/web/tests/fixtures/v1-site/og
echo "notes" > crates/web/tests/fixtures/v1-site/og/NOTES.md
run_hq "$base"
expect_rc F1 0
grep -qE -- '^cargo test .*-p netray-web( |$)' "$HQ_CARGO_LOG" \
    || fail F1 "no 'cargo test' with -p netray-web in cargo log: $(tr '\n' ';' < "$HQ_CARGO_LOG")"

reset_case
mkdir -p crates/ip/data
echo "notes" > crates/ip/data/README.md
run_hq "$base"
expect_rc F1 0
grep -qxF "cargo test -p netray-ip --lib" "$HQ_CARGO_LOG" \
    || fail F1 "no 'cargo test -p netray-ip --lib' in cargo log: $(tr '\n' ';' < "$HQ_CARGO_LOG")"

reset_case
echo "edit" >> crates/dns/README.md
run_hq "$base"
expect_rc F1 0
grep -qE '^cargo (fmt|clippy)' "$HQ_CARGO_LOG" \
    && fail F1 "a crate-root README selected a crate closure: $(tr '\n' ';' < "$HQ_CARGO_LOG")"

hq_finish "harness-quick review F1"
