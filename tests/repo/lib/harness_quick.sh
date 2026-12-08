# Support for tests/repo/test_harness_quick_p2_c*.sh: sourced, defines functions only.
# hq_setup builds a throwaway clone with logging `just` and `cargo` stubs on PATH (inside the
# stubs `cargo metadata` reaches the real cargo) and leaves the caller in the clone.

hq_setup() {
    root=$PWD
    REAL_JUST=$(command -v just) || { echo "FAIL: just not found"; exit 1; }
    REAL_CARGO=$(command -v cargo) || { echo "FAIL: cargo not found"; exit 1; }
    tmp=$(mktemp -d) || { echo "FAIL: mktemp failed"; exit 1; }
    trap 'rm -rf "$tmp"' EXIT
    failed=()

    export GIT_CONFIG_COUNT=4
    export GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false
    export GIT_CONFIG_KEY_1=tag.gpgsign GIT_CONFIG_VALUE_1=false
    export GIT_CONFIG_KEY_2=user.name GIT_CONFIG_VALUE_2=quick-test
    export GIT_CONFIG_KEY_3=user.email GIT_CONFIG_VALUE_3=quick-test@example.com

    stubs=$tmp/stubs
    mkdir -p "$stubs" || { echo "FAIL: cannot create stubs dir"; exit 1; }
    HQ_JUST_LOG=$tmp/just.log
    HQ_CARGO_LOG=$tmp/cargo.log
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
var="STUB_RC_cargo_${1//-/_}"
if [ -n "${!var+x}" ]; then exit "${!var}"; fi
exit "${STUB_RC_cargo:-0}"
EOF
    chmod +x "$stubs/just" "$stubs/cargo" || { echo "FAIL: chmod stubs"; exit 1; }

    clone=$tmp/clone
    git clone -q "$root" "$clone" || { echo "FAIL: clone failed"; exit 1; }
    cp "$root/justfile" "$clone/justfile" || { echo "FAIL: copy justfile"; exit 1; }
    if [ -d "$root/scripts" ]; then
        mkdir -p "$clone/scripts" && cp -R "$root/scripts/." "$clone/scripts/" \
            || { echo "FAIL: copy scripts"; exit 1; }
    fi
    cd "$clone" || { echo "FAIL: cannot cd to clone"; exit 1; }
    local f
    for f in specs/rules/a.md docs/ip-enrichment.md CONTRIBUTING.md tests/repo/test_verbs.sh; do
        if [ ! -e "$f" ]; then
            mkdir -p "$(dirname "$f")" && echo "base" > "$f" || { echo "FAIL: create $f"; exit 1; }
        fi
    done
    git add -A || { echo "FAIL: git add"; exit 1; }
    git commit -qm "test base" --allow-empty || { echo "FAIL: cannot commit base"; exit 1; }
    base=$(git rev-parse HEAD) || { echo "FAIL: rev-parse"; exit 1; }
    export root base HQ_JUST_LOG HQ_CARGO_LOG REAL_CARGO
}

reset_case() {
    git reset -q --hard "$base" && git clean -qfdx
    : > "$HQ_JUST_LOG"
    : > "$HQ_CARGO_LOG"
    local v
    for v in $(compgen -v STUB_RC_); do unset "$v"; done
}

OUT="" RC=0
run_hq() { # run_hq <args...>: the real just calls the recipe; PATH holds the stubs
    OUT=$(PATH="$stubs:$PATH" "$REAL_JUST" --justfile "$clone/justfile" \
        --working-directory "$clone" harness-quick "$@" 2>&1)
    RC=$?
}

fail() { # fail <id> <message>
    echo "FAIL $1: $2"
    failed+=("$1")
}
first_line() { printf '%s\n' "$OUT" | head -n 1; }
expect_rc() { # expect_rc <id> <rc>
    [ "$RC" -eq "$2" ] || fail "$1" "exit $RC, expected $2; output: $OUT"
}
expect_first() { # expect_first <id> <line>
    [ "$(first_line)" = "$2" ] || fail "$1" "first line '$(first_line)', expected '$2'"
}
expect_out() { # expect_out <id> <fixed string>
    printf '%s\n' "$OUT" | grep -qF -- "$2" || fail "$1" "output lacks '$2'; output: $OUT"
}
expect_no_out() { # expect_no_out <id> <fixed string>
    ! printf '%s\n' "$OUT" | grep -qF -- "$2" || fail "$1" "output has '$2'; output: $OUT"
}

hq_finish() { # hq_finish <label>
    if [ "${#failed[@]}" -gt 0 ]; then
        echo "FAILED: $(printf '%s\n' "${failed[@]}" | sort -u | tr '\n' ' ')"
        exit 1
    fi
    echo "PASS: $1"
    exit 0
}
