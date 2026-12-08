#!/usr/bin/env bash
# quick-netray Phase 2 C4: a delta that edits crates/dns/src/lib.rs runs test-repo, fmt, clippy and
# one cargo test over netray-dns, netray-web and netray, and never adlc-verify.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
source tests/repo/lib/harness_quick.sh
hq_setup

pkgs() { # pkgs <cargo log line>: the -p package names, sorted, space-joined
    printf '%s\n' "$1" | tr ' ' '\n' | awk 'p {print; p=0} $0 == "-p" {p=1}' | sort | tr '\n' ' '
}

reset_case
mkdir -p crates/dns/src && echo "// edit" >> crates/dns/src/lib.rs
run_hq "$base"
expect_rc C4 0

grep -qxF 'just test-repo' "$HQ_JUST_LOG" || fail C4 "just test-repo not run: $(cat "$HQ_JUST_LOG")"
grep -qxF 'just adlc-verify' "$HQ_JUST_LOG" && fail C4 "just adlc-verify ran"
grep -qxF 'cargo fmt --all -- --check' "$HQ_CARGO_LOG" || fail C4 "cargo fmt --all -- --check not run: $(cat "$HQ_CARGO_LOG")"

want="netray netray-dns netray-web "
clippy=$(grep -E '^cargo clippy( |$)' "$HQ_CARGO_LOG")
[ "$(printf '%s\n' "$clippy" | grep -c .)" = 1 ] || fail C4 "expected one cargo clippy line, got: $clippy"
[ "$(pkgs "$clippy")" = "$want" ] || fail C4 "clippy packages '$(pkgs "$clippy")', expected '$want'"
case " $clippy " in *" --all-features "*) ;; *) fail C4 "clippy lacks --all-features: $clippy" ;; esac

tests=$(grep -E '^cargo test( |$)' "$HQ_CARGO_LOG")
[ "$(printf '%s\n' "$tests" | grep -c .)" = 1 ] || fail C4 "expected one cargo test line, got: $tests"
[ "$(pkgs "$tests")" = "$want" ] || fail C4 "cargo test packages '$(pkgs "$tests")', expected '$want'"

hq_finish "harness-quick phase 2 C4"
