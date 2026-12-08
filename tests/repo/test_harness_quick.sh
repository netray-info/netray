#!/usr/bin/env bash
# quick-netray Phase 1 (C1-C22): `just harness-quick <base>` routes a delta to checks and answers
# 0 (all selected checks passed), 1 (refused) or 2 (could not check).
# Drives the real recipe in a throwaway clone; `cargo` and `just` on PATH are logging stubs whose
# exit codes the test sets per recipe. Writes only under its mktemp dir.
set -uo pipefail
cd "$(dirname "$0")/../.." || { echo "FAIL: cannot cd to repo root"; exit 1; }
root=$PWD

# Resolve the real tools before PATH is altered.
REAL_JUST=$(command -v just) || { echo "FAIL: just not found"; exit 1; }
REAL_CARGO=$(command -v cargo) || { echo "FAIL: cargo not found"; exit 1; }
export REAL_CARGO

tmp=$(mktemp -d) || { echo "FAIL: mktemp failed"; exit 1; }
trap 'rm -rf "$tmp"' EXIT

failed=()
fail() { # fail <C-id> <message>
    echo "FAIL $1: $2"
    failed+=("$1")
}

# Own identity, signing off: the real global git config is never consulted for commits.
export GIT_CONFIG_COUNT=4
export GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false
export GIT_CONFIG_KEY_1=tag.gpgsign GIT_CONFIG_VALUE_1=false
export GIT_CONFIG_KEY_2=user.name GIT_CONFIG_VALUE_2=quick-test
export GIT_CONFIG_KEY_3=user.email GIT_CONFIG_VALUE_3=quick-test@example.com

repo_status_before=$(git -C "$root" status --porcelain)

# ---- C1: the recipe text ------------------------------------------------------------------
if ! grep -B2 -E '^harness-quick( |:)' "$root/justfile" | grep -q '^\[positional-arguments\]'; then
    fail C1 "justfile has no harness-quick recipe preceded by [positional-arguments]"
fi
if ! grep -A3 -E '^harness-quick( |:)' "$root/justfile" | grep -qF 'bash scripts/harness-quick.sh "$@"'; then
    fail C1 'harness-quick recipe does not run: bash scripts/harness-quick.sh "$@"'
fi

# ---- stubs --------------------------------------------------------------------------------
stubs=$tmp/stubs
mkdir -p "$stubs"
export HQ_JUST_LOG=$tmp/just.log HQ_CARGO_LOG=$tmp/cargo.log
cat > "$stubs/just" <<'EOF'
#!/usr/bin/env bash
echo "just $*" >> "$HQ_JUST_LOG"
echo "stub-output just $*"
var="STUB_RC_${1//-/_}"
exit "${!var:-0}"
EOF
cat > "$stubs/cargo" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = metadata ]; then exec "$REAL_CARGO" "$@"; fi
echo "cargo $*" >> "$HQ_CARGO_LOG"
echo "stub-output cargo $*"
exit "${STUB_RC_cargo:-0}"
EOF
chmod +x "$stubs/just" "$stubs/cargo"

# ---- throwaway clone ----------------------------------------------------------------------
clone=$tmp/clone
git clone -q "$root" "$clone" || { echo "FAIL: clone failed"; exit 1; }
cp "$root/justfile" "$clone/justfile"
if [ -d "$root/scripts" ]; then
    mkdir -p "$clone/scripts"
    cp -R "$root/scripts/." "$clone/scripts/"
fi
cd "$clone" || exit 1
for f in specs/rules/a.md docs/ip-enrichment.md CONTRIBUTING.md tests/repo/test_verbs.sh; do
    if [ ! -e "$f" ]; then
        mkdir -p "$(dirname "$f")"
        echo "base" > "$f"
    fi
done
git add -A
git commit -qm "test base" --allow-empty || { echo "FAIL: cannot commit base"; exit 1; }
base=$(git rev-parse HEAD)

reset_case() {
    git reset -q --hard "$base" && git clean -qfdx
    : > "$HQ_JUST_LOG"
    : > "$HQ_CARGO_LOG"
    unset STUB_RC_adlc_verify STUB_RC_test_repo STUB_RC_cargo
}

OUT="" RC=0
run_hq() { # run_hq <args...>: the real just calls the recipe; PATH holds the stubs
    OUT=$(PATH="$stubs:$PATH" "$REAL_JUST" --justfile "$clone/justfile" \
        --working-directory "$clone" harness-quick "$@" 2>&1)
    RC=$?
}
first_line() { printf '%s\n' "$OUT" | head -n 1; }
count_log() { grep -cxF "$1" "$2" || true; }
expect_rc() { # expect_rc <C-id> <rc>
    [ "$RC" -eq "$2" ] || fail "$1" "exit $RC, expected $2; output: $OUT"
}
expect_first() { # expect_first <C-id> <line>
    [ "$(first_line)" = "$2" ] || fail "$1" "first line '$(first_line)', expected '$2'"
}
expect_out() { # expect_out <C-id> <fixed string>
    printf '%s\n' "$OUT" | grep -qF -- "$2" || fail "$1" "output lacks '$2'; output: $OUT"
}
expect_no_cargo_work() { # expect_no_cargo_work <C-id>
    [ ! -s "$HQ_CARGO_LOG" ] || fail "$1" "cargo ran: $(cat "$HQ_CARGO_LOG")"
}
expect_only_just() { # expect_only_just <C-id> <recipe>
    [ "$(cat "$HQ_JUST_LOG")" = "just $2" ] || fail "$1" "just calls were '$(tr '\n' ';' < "$HQ_JUST_LOG")', expected only 'just $2'"
}

# ---- C12, C13, C2: could not check --------------------------------------------------------
reset_case; run_hq
expect_rc C12 2; expect_first C12 "harness-quick: could not check: no base commit given"
reset_case; run_hq ""
expect_rc C2 2; expect_first C2 "harness-quick: could not check: no base commit given"
reset_case; run_hq nosuchref
expect_rc C13 2; expect_first C13 "harness-quick: could not check: nosuchref is no commit"
reset_case; run_hq "$base" "$base"
expect_rc C2 2; expect_first C2 "harness-quick: could not check: one base commit expected"

# ---- C4, C11: empty delta -----------------------------------------------------------------
reset_case; run_hq "$base"
expect_rc C11 0; expect_first C11 "harness-quick: nothing selected"
expect_rc C4 0; expect_first C4 "harness-quick: nothing selected"
[ ! -s "$HQ_JUST_LOG" ] || fail C4 "a check ran on an empty delta"

# ---- C14, C5: global input beats everything, adlc-verify once -----------------------------
reset_case
echo "# x" >> Cargo.lock
mkdir -p crates/dns/src && echo "// x" >> crates/dns/src/lib.rs
run_hq "$base"
expect_rc C14 0
expect_out C14 "global input Cargo.lock"
expect_out C5 "harness-quick: adlc-verify selected: global input Cargo.lock"
[ "$(count_log 'just adlc-verify' "$HQ_JUST_LOG")" = 1 ] || fail C14 "just adlc-verify not run exactly once: $(cat "$HQ_JUST_LOG")"
expect_only_just C5 adlc-verify
grep -q '^cargo test' "$HQ_CARGO_LOG" && fail C14 "cargo test ran"
expect_no_cargo_work C5

# C5 table: each global input, a global path that is also Markdown, and the first global path named.
for g in justfile package.json package-lock.json rust-toolchain.toml deny.toml adlc.toml harness.toml \
    scripts/anything.sh scripts/README.md .cargo/config.toml .github/workflows/x.yml \
    .gitea/workflows/x.yml tests/fixtures/x.json tests/acceptance/fixtures/x.json; do
    reset_case
    mkdir -p "$(dirname "$g")"
    echo "# changed" >> "$g"
    run_hq "$base"
    expect_rc C5 0
    expect_out C5 "harness-quick: adlc-verify selected: global input $g"
    expect_only_just C5 adlc-verify
    expect_no_cargo_work C5
done
# A nested package.json is not a global input.
reset_case
mkdir -p crates/web/islands && echo '{}' > crates/web/islands/package.json
run_hq "$base"
printf '%s\n' "$OUT" | grep -qF "global input crates/web/islands/package.json" \
    && fail C5 "nested package.json treated as a global input"

# ---- C6, C15, C3: unknown path, untracked file, spaces -----------------------------------
reset_case
echo x > LICENSE.extra
run_hq "$base"
expect_rc C15 0
expect_out C15 "harness-quick: adlc-verify selected: unknown path LICENSE.extra"
expect_only_just C15 adlc-verify
reset_case
echo x > "my file.txt"
run_hq "$base"
expect_out C3 "unknown path my file.txt"
reset_case
mkdir -p crates/gone/src && echo x > crates/gone/src/lib.rs
run_hq "$base"
expect_out C6 "unknown path crates/gone/src/lib.rs"
expect_only_just C6 adlc-verify
reset_case
echo x > crates/loose.txt
run_hq "$base"
expect_out C6 "unknown path crates/loose.txt"

# C3: committed and uncommitted changes against base as given (not its merge base).
reset_case
echo "committed" >> CONTRIBUTING.md; git add -A; git commit -qm c1
echo "more" >> docs/ip-enrichment.md
run_hq "$base"
expect_rc C3 0
expect_out C3 "CONTRIBUTING.md"
expect_out C3 "docs/ip-enrichment.md"
git reset -q --hard "$base"
# Against the newer commit the committed change is no longer in the delta.
reset_case
echo "committed" >> CONTRIBUTING.md; git add -A; git commit -qm c2
head2=$(git rev-parse HEAD)
echo "later" >> docs/ip-enrichment.md
run_hq "$head2"
printf '%s\n' "$OUT" | grep -qF "CONTRIBUTING.md" && fail C3 "delta against $head2 still names a path committed before it"
expect_out C3 "docs/ip-enrichment.md"

# ---- C16, C7: Markdown only -> test-repo only ---------------------------------------------
reset_case
echo "edit" >> CONTRIBUTING.md
run_hq "$base"
expect_rc C16 0
expect_out C16 "harness-quick: test-repo selected: "
expect_only_just C16 test-repo
expect_no_cargo_work C16

# C7 table: every route that selects test-repo only.
for p in README.md crates/dns/README.md specs/sdd/v2.md .adlc/measurements/x.jsonl docs/ip-enrichment.md \
    tests/repo/test_verbs.sh tests/acceptance/x.spec.ts tests/acceptance/notes.md Dockerfile .dockerignore; do
    reset_case
    mkdir -p "$(dirname "$p")"
    echo "edit" >> "$p"
    run_hq "$base"
    expect_rc C7 0
    expect_out C7 "harness-quick: test-repo selected: "
    expect_only_just C7 test-repo
done

# ---- C17: deletion ------------------------------------------------------------------------
reset_case
git rm -q docs/ip-enrichment.md
run_hq "$base"
expect_rc C17 0
expect_only_just C17 test-repo

# ---- C18: rename, both sides --------------------------------------------------------------
reset_case
git mv specs/rules/a.md specs/rules/b.md
run_hq "$base"
expect_rc C18 0
expect_out C18 "specs/rules/a.md"
expect_out C18 "specs/rules/b.md"
expect_only_just C18 test-repo

# ---- C19: tests/repo only, no reader scan, no cargo ---------------------------------------
reset_case
echo "# edit" >> tests/repo/test_verbs.sh
run_hq "$base"
expect_rc C19 0
expect_only_just C19 test-repo
expect_no_cargo_work C19

# ---- C20, C8: refused ---------------------------------------------------------------------
reset_case
echo "changed" >> Cargo.lock
STUB_RC_adlc_verify=1 run_hq "$base"
expect_rc C20 1
expect_first C20 "harness-quick: refused: adlc-verify"
expect_out C8 "harness-quick: adlc-verify selected: global input Cargo.lock"
expect_out C8 "stub-output just adlc-verify"
reset_case
echo "edit" >> CONTRIBUTING.md
STUB_RC_test_repo=1 run_hq "$base"
expect_rc C8 1
expect_first C8 "harness-quick: refused: test-repo"
expect_out C8 "harness-quick: test-repo selected: "
expect_out C8 "stub-output just test-repo"

# ---- C21, C9: green -----------------------------------------------------------------------
reset_case
echo "edit" >> CONTRIBUTING.md
STUB_RC_test_repo=0 run_hq "$base"
expect_rc C21 0
printf '%s\n' "$OUT" | grep -qF "refused" && fail C21 "refused line on a green run: $OUT"
expect_out C9 "harness-quick: test-repo selected: "
expect_out C9 "stub-output just test-repo"

# ---- C10: the stubs did the work; the real repository is untouched ------------------------
[ "$(git -C "$root" status --porcelain)" = "$repo_status_before" ] \
    || fail C10 "the real repository changed while the check ran"

# ---- C22: no global identity, commit.gpgsign=true in the environment ----------------------
if [ -z "${HQ_NESTED:-}" ]; then
    n=$tmp/nested
    mkdir -p "$n/home" "$n/tmp"
    : > "$n/gitconfig"
    nested_out=$(cd "$root" && env HQ_NESTED=1 HOME="$n/home" TMPDIR="$n/tmp" \
        CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}" RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}" \
        GIT_CONFIG_GLOBAL="$n/gitconfig" GIT_CONFIG_NOSYSTEM=1 \
        GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=true \
        bash "$root/tests/repo/test_harness_quick.sh" 2>&1)
    nested_rc=$?
    [ "$nested_rc" -eq 0 ] || fail C22 "run without global identity exited $nested_rc: $(printf '%s\n' "$nested_out" | tail -n 5)"
    [ -z "$(ls -A "$n/tmp")" ] || fail C22 "temp dir not cleaned: $(ls -A "$n/tmp")"
    [ -z "$(ls -A "$n/home")" ] || fail C22 "files written to HOME: $(ls -A "$n/home")"
    [ "$(git -C "$root" status --porcelain)" = "$repo_status_before" ] \
        || fail C22 "the real repository changed"
fi

if [ "${#failed[@]}" -gt 0 ]; then
    echo "FAILED: $(printf '%s\n' "${failed[@]}" | sort -u | tr '\n' ' ')"
    exit 1
fi
echo "PASS: harness-quick phase 1 (C1-C22)"
