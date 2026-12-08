#!/usr/bin/env bash
# quick-netray Phase 2, C5: a delta editing crates/store/src/lib.rs selects exactly netray-store,
# netray-web and netray (clippy -p flags and the cargo test -p set); netray-dns is not tested.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

pkgs() { # pkgs <log prefix>: sorted, space-joined -p values of the matching cargo log lines
    grep -E "^cargo $1( |\$)" "$HQ_CARGO_LOG" | tr ' ' '\n' | awk '$0=="-p"{getline; print}' | sort -u | tr '\n' ' '
}

reset_case
echo "// edit" >> crates/store/src/lib.rs
run_hq "$base"
expect_rc C5 0
want="netray netray-store netray-web "
[ "$(pkgs clippy)" = "$want" ] || fail C5 "clippy packages '$(pkgs clippy)', expected '$want'"
[ "$(pkgs test)" = "$want" ] || fail C5 "cargo test packages '$(pkgs test)', expected '$want'"
grep -qE '^cargo test .*netray-dns' "$HQ_CARGO_LOG" && fail C5 "netray-dns was tested"

hq_finish "harness-quick phase 2 C5"
