#!/usr/bin/env bash
# quick-netray Phase 3 (C2): a delta editing specs/sdd/v2.md runs the netray-web integration
# modules whose sources mention that path (openapi_sdd, api_dns_document) besides just test-repo.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

reset_case
mkdir -p specs/sdd
echo "edit" >> specs/sdd/v2.md
run_hq "$base"
expect_rc C2 0
grep -qxF "just test-repo" "$HQ_JUST_LOG" \
    || fail C2 "just test-repo not run: $(tr '\n' ';' < "$HQ_JUST_LOG")"
for m in openapi_sdd api_dns_document; do
    grep -q -- "^cargo test -p netray-web --test it ${m}::" "$HQ_CARGO_LOG" \
        || fail C2 "no 'cargo test -p netray-web --test it ${m}::' line in: $(tr '\n' ';' < "$HQ_CARGO_LOG")"
done

hq_finish "harness-quick phase 3 C2"
