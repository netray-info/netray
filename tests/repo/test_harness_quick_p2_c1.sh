#!/usr/bin/env bash
# quick-netray Phase 2 C1 (R8): a non-Markdown path under crates/<dir>/ selects test-repo and the
# package at crates/<dir> plus every workspace dependant, transitively (normal, dev, build).
# The expected set comes from `cargo metadata --no-deps` of the clone, mapped by manifest_path.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

# expected_set <dir>: package names, sorted, one per line
expected_set() {
    cargo metadata --format-version 1 --no-deps | python3 -I -c '
import json, sys, os
m = json.load(sys.stdin)
d = sys.argv[1]
pk = {p["name"]: p for p in m["packages"]}
start = [n for n, p in pk.items() if os.path.dirname(p["manifest_path"]).endswith("/crates/" + d)]
sel = set(start)
changed = True
while changed:
    changed = False
    for n, p in pk.items():
        if n not in sel and any(dep["name"] in sel for dep in p["dependencies"]):
            sel.add(n)
            changed = True
print("\n".join(sorted(sel)))
' "$1"
}

# logged_set <log> <tool subcommand>: the -p package names on those lines, sorted unique
logged_set() {
    grep -E "^cargo $2( |\$)" "$1" | grep -oE -- '-p [^ ]+' | awk '{print $2}' | sort -u
}

for d in dns common store; do
    reset_case
    mkdir -p "crates/$d/src" && echo "// edit" >> "crates/$d/src/lib.rs"
    run_hq "$base"
    id="C1-$d"
    want=$(expected_set "$d")
    [ -n "$want" ] || fail "$id" "no package at crates/$d in cargo metadata"
    expect_out "$id" "harness-quick: test-repo selected: crates/$d/src/lib.rs"
    expect_no_out "$id" "adlc-verify selected"
    got=$(logged_set "$HQ_CARGO_LOG" clippy)
    [ "$got" = "$want" ] || fail "$id" "clippy -p set '$(echo $got)', expected '$(echo $want)'"
    got=$(logged_set "$HQ_CARGO_LOG" test)
    [ "$got" = "$want" ] || fail "$id" "cargo test -p set '$(echo $got)', expected '$(echo $want)'"
done

# A crates/<dir>/ with no package beside a real crate edit: the unknown path wins (R6), the
# closure is never computed, so the stray directory never turns into "could not check".
reset_case
mkdir -p crates/gone/src && echo "// x" > crates/gone/src/lib.rs
echo "// x" >> crates/dns/src/lib.rs
run_hq "$base"
[ "$RC" -eq 0 ] || fail C1-gone "exit $RC, expected 0; output: $OUT"
expect_out C1-gone "harness-quick: adlc-verify selected: unknown path crates/gone/src/lib.rs"
[ ! -s "$HQ_CARGO_LOG" ] || fail C1-gone "cargo ran: $(cat "$HQ_CARGO_LOG")"

hq_finish "harness-quick phase 2 C1 (crate closure)"
