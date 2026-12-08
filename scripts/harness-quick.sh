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

# ---- workspace: the package table, read once and only for the closure ----------------------
meta=""
pkg_table=""
load_workspace() {
    [ -z "$pkg_table" ] || return 0
    meta=$(cargo metadata --format-version 1 --no-deps 2>&1) || could_not_check "cargo metadata failed"
    pkg_table=$(printf '%s' "$meta" | python3 -I -c '
import json, os, sys
m = json.load(sys.stdin)
root = m["workspace_root"]
for p in m["packages"]:
    print(os.path.relpath(os.path.dirname(p["manifest_path"]), root) + "\t" + p["name"])
') || could_not_check "cargo metadata unreadable"
    [ -n "$pkg_table" ] || could_not_check "cargo metadata lists no package"
}

# ---- routing ------------------------------------------------------------------------------
first_global=""
first_unknown=""
reason_test_repo=""
reason_frontend=""
start_dirs=()
crate_paths=()
doc_paths=() # Phase 3 reader-scan input, unused until then

add_reason() { # add_reason <variable> <path>
    if [ -z "${!1}" ]; then
        printf -v "$1" '%s' "$2"
    else
        printf -v "$1" '%s, %s' "${!1}" "$2"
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
            add_reason reason_test_repo "$p"
            doc_paths+=("$p")
            return
            ;;
    esac
    case "$p" in
        tests/repo/* | tests/acceptance/* | Dockerfile | .dockerignore)
            add_reason reason_test_repo "$p"
            return
            ;;
    esac
    case "$p" in
        crates/web/islands/*)
            add_reason reason_test_repo "$p"
            add_reason reason_frontend "$p"
            start_dirs+=(crates/web)
            return
            ;;
        crates/*/*)
            local d=${p#crates/}
            d=crates/${d%%/*}
            if [ -f "$d/Cargo.toml" ]; then
                add_reason reason_test_repo "$p"
                crate_paths+=("$p")
                start_dirs+=("$d")
                return
            fi
            ;;
    esac
    [ -n "$first_unknown" ] || first_unknown=$p
}

for p in "${delta[@]}"; do
    route "$p"
done

# ---- closure: the start packages, their workspace dependants, dependencies first ---------------
pkgs=()
pkg_dirs=()
if [ -z "$first_global" ] && [ -z "$first_unknown" ] && [ "${#start_dirs[@]}" -gt 0 ]; then
    load_workspace
    for p in ${crate_paths[@]+"${crate_paths[@]}"}; do
        d=${p#crates/}
        d=crates/${d%%/*}
        if ! printf '%s\n' "$pkg_table" | cut -f1 | grep -qxF "$d"; then
            first_unknown=$p
            break
        fi
    done
fi
if [ -z "$first_global" ] && [ -z "$first_unknown" ] && [ "${#start_dirs[@]}" -gt 0 ]; then
    closure=$(printf '%s' "$meta" | python3 -I -c '
import json, os, sys
m = json.load(sys.stdin)
root = m["workspace_root"]
pk = m["packages"]
dirs = {p["name"]: os.path.relpath(os.path.dirname(p["manifest_path"]), root) for p in pk}
sel = {n for n, d in dirs.items() if d in sys.argv[1:]}
changed = True
while changed:
    changed = False
    for p in pk:
        if p["name"] not in sel and any(d["name"] in sel for d in p["dependencies"]):
            sel.add(p["name"])
            changed = True
deps = {p["name"]: {d["name"] for d in p["dependencies"]} & sel for p in pk if p["name"] in sel}
order = []
while len(order) < len(sel):
    nxt = [p["name"] for p in pk if p["name"] in sel and p["name"] not in order and deps[p["name"]] <= set(order)]
    if not nxt:
        nxt = [p["name"] for p in pk if p["name"] in sel and p["name"] not in order]
    order.append(nxt[0])
for n in order:
    print(n + "\t" + dirs[n])
' "${start_dirs[@]}") || could_not_check "cargo metadata unreadable"
    while IFS=$'\t' read -r name dir; do
        [ -n "$name" ] || continue
        pkgs+=("$name")
        pkg_dirs+=("$dir")
    done < <(printf '%s\n' "$closure")
fi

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
    if [ -n "$reason_frontend" ]; then
        select_check check-frontend-dist "$reason_frontend"
        select_check test-frontend "$reason_frontend"
    fi
    if [ "${#pkgs[@]}" -gt 0 ]; then
        names=$(printf ', %s' "${pkgs[@]}")
        for c in fmt clippy test; do
            select_check "$c" "packages ${names#, }"
        done
    fi
fi

if [ "${#selected[@]}" -eq 0 ]; then
    echo "harness-quick: nothing selected"
    exit 0
fi

# ---- run ----------------------------------------------------------------------------------
run_tests() {
    local flags=() ip=0 p i
    for p in "${pkgs[@]}"; do
        if [ "$p" = netray-ip ]; then
            ip=1
        else
            flags+=(-p "$p")
        fi
    done
    if [ "${#flags[@]}" -gt 0 ]; then
        cargo test "${flags[@]}" || return
    fi
    if [ "$ip" -eq 1 ]; then
        cargo test -p netray-ip --lib || return
        cargo test -p netray-ip --features testing --test module --test module_data --test module_ua \
            --test module_v3 --test contract_status --test evidence || return
    fi
    for i in "${!pkg_dirs[@]}"; do
        git ls-files --cached --others --exclude-standard -- "${pkg_dirs[$i]}/tests/it/*.rs" \
            "${pkg_dirs[$i]}/tests/it/**/*.rs" 2>/dev/null | { grep -v '/main\.rs$' || true; } | sed 's/^/ADLC-RAN /'
    done
}

run_check() { # run_check <check>: output on stdout, status returned
    case "$1" in
        adlc-verify) just adlc-verify 2>&1 ;;
        test-repo) just test-repo 2>&1 ;;
        check-frontend-dist | test-frontend) just "$1" 2>&1 ;;
        fmt) cargo fmt --all -- --check 2>&1 ;;
        clippy)
            local flags=() p
            for p in "${pkgs[@]}"; do flags+=(-p "$p"); done
            cargo clippy "${flags[@]}" --all-features -- -D warnings 2>&1
            ;;
        test) run_tests 2>&1 ;;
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
