#!/usr/bin/env bash
# quick-netray Phase 3 (C4): a delta that edits the root README.md scans the needle `README.md`
# alone. The parent directory `.` is never a needle: a `.` needle would select every test target
# whose source holds a dot. A planted target naming README.md must run; a planted dotted decoy
# that does not name it must not, and the cargo test lines equal the README.md-naming targets.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
# shellcheck source=lib/harness_quick.sh
source tests/repo/lib/harness_quick.sh
hq_setup

# Plant two test targets into a new base, so they are not part of the delta.
mkdir -p crates/dns/tests crates/email/tests
cat > crates/dns/tests/readme_probe.rs <<'RS'
// reads README.md
#[test]
fn probe() {}
RS
cat > crates/email/tests/dot_decoy.rs <<'RS'
// a.b.c has dots but names no Markdown file
#[test]
fn decoy() {}
RS
git add -A && git commit -qm "plant probes" || { echo "FAIL: commit probes"; exit 1; }
base=$(git rev-parse HEAD)

reset_case
echo "edit" >> README.md
run_hq "$base"
expect_rc C4 0

grep -q -- '^cargo test.* -p netray-dns.* --test readme_probe' "$HQ_CARGO_LOG" \
    || fail C4 "no cargo test for the README.md-naming target readme_probe: $(cat "$HQ_CARGO_LOG")"
grep -q -- 'dot_decoy' "$HQ_CARGO_LOG" \
    && fail C4 "decoy target dot_decoy selected, so a '.' needle was scanned: $(cat "$HQ_CARGO_LOG")"

expected=$(grep -rlF 'README.md' crates/*/tests --include='*.rs' | wc -l | tr -d ' ')
actual=$(grep -c '^cargo test' "$HQ_CARGO_LOG" || true)
[ "$actual" = "$expected" ] \
    || fail C4 "$actual cargo test lines, expected $expected (one per README.md-naming target): $(cat "$HQ_CARGO_LOG")"

hq_finish "harness-quick phase 3 C4"
