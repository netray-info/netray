#!/usr/bin/env bash
# quick-netray Phase 3 (C1): a Markdown doc in the delta selects, through a fixed-string needle hit
# in crates/*/tests/**/*.rs, one test target: tests/it/<module>.rs -> `--test it <module>::`,
# tests/it/<module>/... -> `--test it <module>::`, tests/it/common/ or tests/it/main.rs ->
# `--test it` (whole target), built with `--features` naming `testing` (netray-http declares it).
# Fixtures are committed into the clone's base, so the delta holds only the doc edit.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
source tests/repo/lib/harness_quick.sh
hq_setup

T=crates/http/tests/it
mkdir -p "$T/p3c1dir" "$T/common" docs
for n in mod dir common main; do echo "base" > "docs/p3c1-$n.md"; done
echo '// see docs/p3c1-mod.md' > "$T/p3c1mod.rs"
echo '// see docs/p3c1-dir.md' > "$T/p3c1dir/inner.rs"
echo '// see docs/p3c1-common.md' > "$T/common/p3c1helper.rs"
cp crates/http/tests/it/main.rs /tmp/.p3c1-main.$$ && cat /tmp/.p3c1-main.$$ > "$T/main.rs" && rm -f /tmp/.p3c1-main.$$
echo '// see docs/p3c1-main.md' >> "$T/main.rs"
git add -A && git commit -qm "p3c1 fixtures" || { echo "FAIL: fixture commit"; exit 1; }
base=$(git rev-parse HEAD)

# tests_lines: the cargo test lines of the log that run the `it` target of netray-http
it_lines() { grep -E '^cargo test( |$)' "$HQ_CARGO_LOG" | grep -- '-p netray-http' | grep -E -- '--test it( |$)'; }

check_case() { # check_case <id> <doc> <want: module name or "" for the whole target>
    reset_case
    echo "edit" >> "$2"
    run_hq "$base"
    expect_rc "$1" 0
    local lines n
    lines=$(it_lines)
    if [ -n "$3" ]; then
        n=$(printf '%s\n' "$lines" | grep -cE -- "--test it( --features [^ ]+)? $3::( |$)")
        [ "$n" = 1 ] || fail "$1" "expected one '--test it $3::' line for netray-http, log: $(cat "$HQ_CARGO_LOG")"
    else
        [ "$(printf '%s\n' "$lines" | grep -c .)" = 1 ] && ! printf '%s\n' "$lines" | grep -q '::' \
            || fail "$1" "expected one whole-target '--test it' line without '::', log: $(cat "$HQ_CARGO_LOG")"
    fi
    printf '%s\n' "$lines" | grep -qE -- '--features[ =][^ ]*testing' \
        || fail "$1" "no --features with testing on the it line: $lines"
}

check_case C1-module docs/p3c1-mod.md p3c1mod
check_case C1-moddir docs/p3c1-dir.md p3c1dir
check_case C1-common docs/p3c1-common.md ""
check_case C1-main docs/p3c1-main.md ""

hq_finish "harness-quick phase 3 C1"
