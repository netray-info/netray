#!/usr/bin/env bash
# quick-netray Phase 2, C2 (R9): a selected package set runs fmt, per-package clippy and one cargo
# test, in order, stopping at the first failure; netray-ip tests run on their own lines; a green
# run prints one ADLC-RAN line per integration test file of the selected packages.
# Drives the real recipe in a throwaway clone with logging stubs (tests/repo/lib/harness_quick.sh).
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
source tests/repo/lib/harness_quick.sh
hq_setup

cargo_log() { cat "$HQ_CARGO_LOG"; }
expect_cargo_log() { # expect_cargo_log <id> <expected log text>
    [ "$(cargo_log)" = "$2" ] || fail "$1" "cargo log was '$(cargo_log | tr '\n' ';')', expected '$(printf '%s' "$2" | tr '\n' ';')'"
}

# The --features testing line of test-rust-offline, read from the justfile.
ip_features_line=$(grep -E '^[[:space:]]+cargo test -p netray-ip --features testing' "$root/justfile" | head -n 1 | sed -E 's/^[[:space:]]+//')
[ -n "$ip_features_line" ] || fail C2 "justfile test-rust-offline has no netray-ip --features testing line"

# ---- order for a dns edit: fmt, clippy, one test --------------------------------------------
reset_case
mkdir -p crates/dns/src && echo "// x" >> crates/dns/src/lib.rs
run_hq "$base"
expect_rc C2 0
expect_cargo_log C2 "cargo fmt --all -- --check
cargo clippy -p netray-dns -p netray-web -p netray --all-features -- -D warnings
cargo test -p netray-dns -p netray-web -p netray"

# ---- fmt failure stops before clippy and test ----------------------------------------------
reset_case
mkdir -p crates/dns/src && echo "// x" >> crates/dns/src/lib.rs
STUB_RC_cargo_fmt=1 run_hq "$base"
expect_rc C2 1
expect_cargo_log C2 "cargo fmt --all -- --check"
printf '%s\n' "$OUT" | grep -q '^ADLC-RAN ' && fail C2 "ADLC-RAN printed after a failed fmt"

# ---- test failure: no ADLC-RAN -------------------------------------------------------------
reset_case
mkdir -p crates/dns/src && echo "// x" >> crates/dns/src/lib.rs
STUB_RC_cargo_test=1 run_hq "$base"
expect_rc C2 1
printf '%s\n' "$OUT" | grep -q '^ADLC-RAN ' && fail C2 "ADLC-RAN printed after a failed test run"

# ---- netray-ip selected: own lines, excluded from the main test ----------------------------
reset_case
mkdir -p crates/model/src && echo "// x" >> crates/model/src/lib.rs
run_hq "$base"
expect_rc C2 0
grep -qxF "cargo test -p netray-ip --lib" "$HQ_CARGO_LOG" || fail C2 "no 'cargo test -p netray-ip --lib': $(cargo_log | tr '\n' ';')"
grep -qxF "$ip_features_line" "$HQ_CARGO_LOG" || fail C2 "no '$ip_features_line': $(cargo_log | tr '\n' ';')"
grep -E '^cargo test ' "$HQ_CARGO_LOG" | grep -vE '^cargo test -p netray-ip --(lib|features)' | grep -q 'netray-ip' \
    && fail C2 "the main cargo test includes netray-ip"
fmt_n=$(grep -n '^cargo fmt' "$HQ_CARGO_LOG" | head -n 1 | cut -d: -f1)
clip_n=$(grep -n '^cargo clippy' "$HQ_CARGO_LOG" | head -n 1 | cut -d: -f1)
lib_n=$(grep -nxF "cargo test -p netray-ip --lib" "$HQ_CARGO_LOG" | head -n 1 | cut -d: -f1)
{ [ -n "$fmt_n" ] && [ -n "$clip_n" ] && [ -n "$lib_n" ] && [ "$fmt_n" -lt "$clip_n" ] && [ "$clip_n" -lt "$lib_n" ]; } \
    || fail C2 "fmt, clippy, netray-ip tests not in order: $(cargo_log | tr '\n' ';')"

# ---- ADLC-RAN: tracked and untracked integration test files of the selected packages -------
reset_case
mkdir -p crates/dns/src crates/dns/tests/it crates/email/tests/it
echo "// x" >> crates/dns/src/lib.rs
echo "// n" > crates/dns/tests/it/new_case.rs
echo "// m" > crates/dns/tests/it/main.rs
echo "// e" > crates/email/tests/it/other_case.rs
run_hq "$base"
expect_rc C2 0
expect_out C2 "ADLC-RAN crates/dns/tests/it/new_case.rs"
printf '%s\n' "$OUT" | grep -qxF "ADLC-RAN crates/dns/tests/it/main.rs" && fail C2 "ADLC-RAN for main.rs"
printf '%s\n' "$OUT" | grep -qF "ADLC-RAN crates/email/tests/it/" && fail C2 "ADLC-RAN for an unselected package"

hq_finish "harness-quick phase 2 C2"
