#!/usr/bin/env bash
# quick-netray Phase 2 C9: a failing clippy on a dns change refuses with `refused: clippy` as the
# first line, runs no `cargo test`, exits 1 and carries the buffered clippy output.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
source tests/repo/lib/harness_quick.sh
hq_setup

reset_case
mkdir -p crates/dns/src && echo "// x" >> crates/dns/src/lib.rs
STUB_RC_cargo_clippy=1 run_hq "$base"
expect_rc C9 1
expect_first C9 "harness-quick: refused: clippy"
expect_out C9 "stub-output cargo clippy"
if grep -q '^cargo test' "$HQ_CARGO_LOG"; then
    fail C9 "cargo test ran after clippy failed: $(cat "$HQ_CARGO_LOG")"
fi

hq_finish "harness-quick phase 2 C9"
