#!/usr/bin/env bash
# quick-netray Phase 2, C3 (R10): a path under crates/web/islands/ selects test-repo,
# check-frontend-dist, test-frontend and the netray-web package set (netray-web and netray);
# a missing dist is refused as check-frontend-dist (exit 1, never 2); a *.md there follows the
# Markdown rule. Drives the real recipe in a throwaway clone with logging stubs.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

has_line() { grep -qxF -- "$1" "$2"; } # has_line <exact line> <log>

# Non-Markdown paths under islands select all three checks and the netray-web package set.
for p in crates/web/islands/src/app.ts crates/web/islands/package.json; do
    reset_case
    mkdir -p "$(dirname "$p")"
    echo "// edit" >> "$p"
    run_hq "$base"
    expect_rc C3 0
    for r in test-repo check-frontend-dist test-frontend; do
        has_line "just $r" "$HQ_JUST_LOG" || fail C3 "$p: just $r did not run; just calls: $(tr '\n' ';' < "$HQ_JUST_LOG")"
    done
    for pkg in netray-web netray; do
        grep "^cargo clippy " "$HQ_CARGO_LOG" | grep -q -- " -p $pkg .*--all-features -- -D warnings$" \
            || fail C3 "$p: no clippy for $pkg; cargo calls: $(tr '\n' ';' < "$HQ_CARGO_LOG")"
    done
    expect_no_out C3 "unknown path"
done

# A missing islands/dist/islands.js: check-frontend-dist fails, refused (1), never could-not-check (2).
reset_case
mkdir -p crates/web/islands/src
echo "// edit" >> crates/web/islands/src/app.ts
STUB_RC_check_frontend_dist=1 run_hq "$base"
expect_rc C3 1
expect_first C3 "harness-quick: refused: check-frontend-dist"
expect_out C3 "stub-output just check-frontend-dist"

# Neighbour: a Markdown file under islands follows the Markdown rule, not R10.
reset_case
echo "edit" >> crates/web/islands/README.md
run_hq "$base"
expect_rc C3 0
has_line "just test-repo" "$HQ_JUST_LOG" || fail C3 "islands README.md: test-repo did not run"
for r in check-frontend-dist test-frontend; do
    has_line "just $r" "$HQ_JUST_LOG" && fail C3 "islands README.md: just $r ran"
done
# R11: the parent needle crates/web/islands is named by crates/web/tests/it/stream_wire.rs, so
# the reader scan runs that module; no closure fmt, clippy or package-wide test runs.
grep -q -- '^cargo test -p netray-web --test it .*stream_wire::' "$HQ_CARGO_LOG" \
    || fail C3 "islands README.md: no reader-scan stream_wire:: run: $(cat "$HQ_CARGO_LOG")"
grep -v -- '^cargo test -p netray-web --test it ' "$HQ_CARGO_LOG" | grep -q . \
    && fail C3 "islands README.md: cargo ran beyond the reader scan: $(cat "$HQ_CARGO_LOG")"

hq_finish "harness-quick phase 2 C3 (islands selection)"
