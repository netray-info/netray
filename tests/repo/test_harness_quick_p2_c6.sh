#!/usr/bin/env bash
# quick-netray Phase 2, C6: a delta that edits crates/model/src/lib.rs selects netray-ip, which runs as
# `cargo test -p netray-ip --lib` plus the `--features testing` line of the justfile's test-rust-offline
# recipe; the main `cargo test` (several -p) leaves netray-ip out.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
source tests/repo/lib/harness_quick.sh
hq_setup

# The expected features line is read from the justfile: the third command line of test-rust-offline.
features_line=$(awk '/^test-rust-offline:/ {f=1; next} f {n++; if (n==3) {sub(/^[ \t]+/, ""); print; exit}}' "$root/justfile")
case "$features_line" in
    "cargo test -p netray-ip --features testing --test "*) ;;
    *) fail C6 "justfile's third test-rust-offline line is not the netray-ip features line: '$features_line'" ;;
esac

reset_case
mkdir -p crates/model/src && echo "// x" >> crates/model/src/lib.rs
run_hq "$base"
expect_rc C6 0

grep -qxF "cargo test -p netray-ip --lib" "$HQ_CARGO_LOG" \
    || fail C6 "no 'cargo test -p netray-ip --lib' in cargo log: $(tr '\n' ';' < "$HQ_CARGO_LOG")"
grep -qxF "$features_line" "$HQ_CARGO_LOG" \
    || fail C6 "features line '$features_line' not in cargo log: $(tr '\n' ';' < "$HQ_CARGO_LOG")"

# The main cargo test: a cargo test line that is not a netray-ip line; it must not name netray-ip with -p.
main_lines=$(grep -E '^cargo test ' "$HQ_CARGO_LOG" | grep -vE '^cargo test -p netray-ip( |$)' || true)
[ -n "$main_lines" ] || fail C6 "no main cargo test line besides the netray-ip ones"
printf '%s\n' "$main_lines" | grep -qE -- '-p netray-ip( |$)' \
    && fail C6 "main cargo test selects netray-ip: $main_lines"
printf '%s\n' "$main_lines" | grep -qE -- '-p .* -p ' \
    || fail C6 "main cargo test has no several -p: $main_lines"

hq_finish "harness-quick phase 2 C6"
