#!/usr/bin/env bash
# quick-netray Phase 2 C10: a green dns change prints one `ADLC-RAN <path>` line for each
# non-main.rs .rs file under crates/dns/tests/it/ and crates/web/tests/it/, once each, and none
# for crates/email/tests/it/. The expected list comes from `git ls-files` in the clone.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
source tests/repo/lib/harness_quick.sh
hq_setup

reset_case
mkdir -p crates/dns/src
echo "// edit" >> crates/dns/src/lib.rs
run_hq "$base"
expect_rc C10 0

expected=$(git ls-files -- crates/dns/tests/it crates/web/tests/it \
    | grep -E '\.rs$' | grep -vE '(^|/)main\.rs$')
[ -n "$expected" ] || fail C10 "no expected test files found in the clone"

while IFS= read -r f; do
    [ -n "$f" ] || continue
    n=$(printf '%s\n' "$OUT" | grep -cxF "ADLC-RAN $f" || true)
    [ "$n" = 1 ] || fail C10 "'ADLC-RAN $f' printed $n times, expected 1"
done <<< "$expected"

if printf '%s\n' "$OUT" | grep -qE '^ADLC-RAN crates/email/tests/it/'; then
    fail C10 "ADLC-RAN line for crates/email/tests/it/"
fi
if printf '%s\n' "$OUT" | grep -qE '^ADLC-RAN .*/main\.rs$'; then
    fail C10 "ADLC-RAN line for a main.rs"
fi

hq_finish "harness-quick phase 2 C10"
