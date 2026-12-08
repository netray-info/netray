#!/usr/bin/env bash
# Narrowed contract for `harness verify --quick`: routes the delta from <base> to the checks it can
# affect and answers 0 (all selected checks passed), 1 (refused) or 2 (could not check).
set -uo pipefail

could_not_check() {
    echo "harness-quick: could not check: $1"
    exit 2
}

# ---- arguments ----------------------------------------------------------------------------
if [ "$#" -gt 1 ]; then
    could_not_check "one base commit expected"
fi
if [ "$#" -eq 0 ] || [ -z "$1" ]; then
    could_not_check "no base commit given"
fi
base=$1
if ! git rev-parse --verify --quiet "$base^{commit}" >/dev/null 2>&1; then
    could_not_check "$base is no commit"
fi

# ---- delta: diff paths first, then untracked ----------------------------------------------
if ! git diff --no-renames --name-only -z "$base" -- >/dev/null 2>&1; then
    could_not_check "git diff failed"
fi
if ! git ls-files --others --exclude-standard -z >/dev/null 2>&1; then
    could_not_check "git ls-files failed"
fi
delta=()
while IFS= read -r -d '' p; do
    delta+=("$p")
done < <(git diff --no-renames --name-only -z "$base" --)
while IFS= read -r -d '' p; do
    delta+=("$p")
done < <(git ls-files --others --exclude-standard -z)

if [ "${#delta[@]}" -eq 0 ]; then
    echo "harness-quick: nothing selected"
    exit 0
fi

# ---- routing ------------------------------------------------------------------------------
first_global=""
first_unknown=""
reason_test_repo=""
doc_paths=() # Phase 3 reader-scan input, unused in Phase 1

add_reason_test_repo() {
    if [ -z "$reason_test_repo" ]; then
        reason_test_repo=$1
    else
        reason_test_repo="$reason_test_repo, $1"
    fi
}

route() {
    local p=$1
    case "$p" in
        justfile | Cargo.toml | Cargo.lock | package.json | package-lock.json | rust-toolchain.toml | \
            deny.toml | adlc.toml | harness.toml | \
            scripts/* | .cargo/* | .github/workflows/* | .gitea/workflows/* | \
            tests/fixtures/* | tests/acceptance/fixtures/*)
            [ -n "$first_global" ] || first_global=$p
            return
            ;;
    esac
    case "$p" in
        *.md | specs/* | .adlc/* | docs/*)
            add_reason_test_repo "$p"
            doc_paths+=("$p")
            return
            ;;
    esac
    case "$p" in
        tests/repo/* | tests/acceptance/* | Dockerfile | .dockerignore)
            add_reason_test_repo "$p"
            return
            ;;
    esac
    [ -n "$first_unknown" ] || first_unknown=$p
}

for p in "${delta[@]}"; do
    route "$p"
done

# ---- selection ----------------------------------------------------------------------------
selected=()
lines=""
select_check() { # select_check <check> <reason>
    selected+=("$1")
    lines="${lines}harness-quick: $1 selected: $2"$'\n'
}

if [ -n "$first_global" ]; then
    select_check adlc-verify "global input $first_global"
elif [ -n "$first_unknown" ]; then
    select_check adlc-verify "unknown path $first_unknown"
else
    [ -z "$reason_test_repo" ] || select_check test-repo "$reason_test_repo"
fi

if [ "${#selected[@]}" -eq 0 ]; then
    echo "harness-quick: nothing selected"
    exit 0
fi

# ---- run ----------------------------------------------------------------------------------
run_check() { # run_check <check>: output on stdout, status returned
    case "$1" in
        adlc-verify) just adlc-verify 2>&1 ;;
        test-repo) just test-repo 2>&1 ;;
        *) echo "harness-quick: no command for $1"; return 2 ;;
    esac
}

out=""
for check in "${selected[@]}"; do
    res=$(run_check "$check")
    rc=$?
    out="${out}${res}"$'\n'
    if [ "$rc" -ne 0 ]; then
        echo "harness-quick: refused: $check"
        printf '%s' "$lines"
        printf '%s' "$out"
        exit 1
    fi
done
printf '%s' "$lines"
printf '%s' "$out"
exit 0
