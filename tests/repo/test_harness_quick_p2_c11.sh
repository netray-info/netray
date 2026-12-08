#!/usr/bin/env bash
# quick-netray Phase 2, C11: a delta under crates/web/islands/ selects test-repo, check-frontend-dist,
# test-frontend and one cargo test over exactly netray-web and netray; adlc-verify does not run.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=tests/repo/lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

for p in crates/web/islands/src/x.ts; do
    reset_case
    mkdir -p "$(dirname "$p")"
    echo "export const x = 1;" >> "$p"
    run_hq "$base"
    expect_rc C11 0
    for recipe in test-repo check-frontend-dist test-frontend; do
        grep -qxF "just $recipe" "$HQ_JUST_LOG" || fail C11 "just $recipe did not run: $(tr '\n' ';' < "$HQ_JUST_LOG")"
    done
    ! grep -qxF "just adlc-verify" "$HQ_JUST_LOG" || fail C11 "just adlc-verify ran"
    # Every `cargo test` line: the -p set over all such lines must be exactly netray and netray-web.
    pkgs=$(grep '^cargo test' "$HQ_CARGO_LOG" | tr ' ' '\n' | awk '$0 == "-p" { getline; print }' | sort -u | tr '\n' ' ')
    [ "$pkgs" = "netray netray-web " ] || fail C11 "cargo test -p set was '$pkgs', expected 'netray netray-web ': $(cat "$HQ_CARGO_LOG")"
done

hq_finish "harness-quick phase 2 C11"
