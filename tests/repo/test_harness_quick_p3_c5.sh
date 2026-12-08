#!/usr/bin/env bash
# quick-netray Phase 3 (C5): a delta editing specs/sdd/v2.md and crates/web/src/lib.rs runs
# netray-web's tests once (the closure run) with no separate `--test it openapi_sdd::` run; the
# contrast, specs/sdd/v2.md alone, selects the reader scan's `--test it openapi_sdd::` run.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

# ---- C5: SDD edit together with a netray-web source file -----------------------------------
reset_case
mkdir -p specs/sdd crates/web/src
echo "edit" >> specs/sdd/v2.md
echo "// edit" >> crates/web/src/lib.rs
run_hq "$base"
expect_rc C5 0
n=$(grep -c '^cargo test.*netray-web' "$HQ_CARGO_LOG")
[ "$n" -eq 1 ] || fail C5 "$n cargo test lines name netray-web, expected 1: $(cat "$HQ_CARGO_LOG")"
grep -qF -- '--test it openapi_sdd::' "$HQ_CARGO_LOG" \
    && fail C5 "separate openapi_sdd run: $(cat "$HQ_CARGO_LOG")"
grep -qF -- 'api_dns_document::' "$HQ_CARGO_LOG" \
    && fail C5 "separate api_dns_document run: $(cat "$HQ_CARGO_LOG")"

# ---- contrast: specs/sdd/v2.md alone ---------------------------------------------------------
reset_case
mkdir -p specs/sdd
echo "edit" >> specs/sdd/v2.md
run_hq "$base"
expect_rc C5 0
grep -q -- '^cargo test.* -p netray-web --test it openapi_sdd::' "$HQ_CARGO_LOG" \
    || fail C5 "contrast: no 'cargo test -p netray-web --test it openapi_sdd::' in: $(cat "$HQ_CARGO_LOG")"

hq_finish "harness-quick phase 3 C5"
