#!/usr/bin/env bash
# Advisory hygiene, read from deny.toml and Cargo.lock only (offline, no cargo-deny).
#   1. the [advisories] ignore list is exactly the expected set
#   2. every ignored ID has a comment directly above it naming its dependency path
#   3. Cargo.lock has no rustls-pemfile package
#   4. Cargo.lock's time package is >= 0.3.47
#   5. crates/common declares rust-version = "1.88"
#   7. every hickory-proto and hickory-net package in Cargo.lock is >= 0.26.1
#   8. Cargo.lock has no rustybuzz or ttf-parser package (resvg/usvg 0.48, fontdb 0.24)
#   6. the comment check can fail: it is run over a fixture with one uncommented ID
#   9. the RUSTSEC-2026-0459 and RUSTSEC-2026-0543 comments carry an `Expires: YYYY-MM-DD` date (format only,
#      no calendar check, no clock); fixtures cover a missing date (fails), a past date
#      (passes) and the other IDs needing none
#
# Phase 2 tightens EXPECTED_IGNORES to the three hickory/paste-free remainder;
# edit only that variable (ADLC-Test-Change).
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1

EXPECTED_IGNORES="RUSTSEC-2024-0436 RUSTSEC-2026-0459 RUSTSEC-2026-0374 RUSTSEC-2024-0449 RUSTSEC-2026-0543"

fails=0
fail() { echo "FAIL: $1"; fails=1; }

# parse_ignores FILE: prints "ID<TAB>comment text" per ignore entry. The comment is
# the run of '#' lines directly above the ID (a blank line or a non-ID line cuts
# it off); IDs listed back to back share the comment above the first of them.
parse_ignores() {
  awk '
    /^\[/ { inadv = ($0 == "[advisories]"); inign = 0; next }
    inadv && /^ignore[ \t]*=[ \t]*\[/ { inign = 1; buf = ""; next }
    inign && /^\][ \t]*$/ { inign = 0; next }
    inign && /^[ \t]*#/ { sub(/^[ \t]*#[ \t]*/, ""); buf = buf " " $0; prev = "c"; next }
    inign && /^[ \t]*$/ { buf = ""; next }
    inign && match($0, /"RUSTSEC-[0-9]+-[0-9]+"/) {
      id = substr($0, RSTART + 1, RLENGTH - 2)
      printf "%s\t%s\n", id, buf
    }
  ' "$1"
}

# check_ignores FILE EXPECTED: fails (returns 1) on an empty parse, a set mismatch,
# or an ID whose comment lacks the keywords for its dependency path.
check_ignores() {
  local file=$1 expected=$2 rc=0 parsed ids n id comment
  parsed=$(parse_ignores "$file")
  n=$(printf '%s' "$parsed" | grep -c . )
  echo "read $file: $n ignore entries"
  [ "$n" -gt 0 ] || { echo "FAIL: $file: ignore list parsed to zero IDs"; return 1; }
  ids=$(printf '%s\n' "$parsed" | cut -f1 | sort | tr '\n' ' ')
  want=$(printf '%s\n' $expected | sort | tr '\n' ' ')
  if [ "$ids" != "$want" ]; then
    echo "FAIL: $file: ignore list is [${ids% }], expected [${want% }]"; rc=1
  fi
  while IFS=$'\t' read -r id comment; do
    [ -n "$id" ] || continue
    if [ -z "${comment// /}" ]; then
      echo "FAIL: $file: $id has no comment naming its dependency path"; rc=1; continue
    fi
    # keywords per ID, matched case-insensitively against the comment text
    case $id in
      RUSTSEC-2026-0206|RUSTSEC-2026-0192)
        echo "$comment" | grep -qiE 'resvg|usvg' && echo "$comment" | grep -qi 'label' \
          || { echo "FAIL: $file: $id comment must mention resvg/usvg and label"; rc=1; } ;;
      RUSTSEC-2024-0436)
        echo "$comment" | grep -qi 'utoipa' \
          || { echo "FAIL: $file: $id comment must mention utoipa"; rc=1; } ;;
      RUSTSEC-2026-0118|RUSTSEC-2026-0119)
        echo "$comment" | grep -qF '0.26.1' && echo "$comment" | grep -qi 'mhost' \
          || { echo "FAIL: $file: $id comment must mention 0.26.1 and mhost"; rc=1; } ;;
      RUSTSEC-2026-0459)
        echo "$comment" | grep -qi 'sqlx' \
          || { echo "FAIL: $file: $id comment must mention sqlx"; rc=1; }
        echo "$comment" | grep -qE 'Expires: [0-9]{4}-[0-9]{2}-[0-9]{2}' \
          || { echo "FAIL: $file: $id comment needs an Expires: YYYY-MM-DD date"; rc=1; } ;;
      RUSTSEC-2026-0374)
        echo "$comment" | grep -qi 'askama' \
          || { echo "FAIL: $file: $id comment must mention askama"; rc=1; } ;;
      RUSTSEC-2024-0449)
        echo "$comment" | grep -qi 'uaparser' && echo "$comment" | grep -qi 'serde_yaml' \
          || { echo "FAIL: $file: $id comment must mention uaparser and serde_yaml"; rc=1; } ;;
      RUSTSEC-2026-0543)
        echo "$comment" | grep -qi 'mhost' \
          || { echo "FAIL: $file: $id comment must mention mhost"; rc=1; }
        echo "$comment" | grep -qE 'Expires: [0-9]{4}-[0-9]{2}-[0-9]{2}' \
          || { echo "FAIL: $file: $id comment needs an Expires: YYYY-MM-DD date"; rc=1; } ;;
    esac
  done <<< "$parsed"
  return $rc
}

# lock_version FILE NAME: version of the first package NAME in a Cargo.lock.
lock_version() {
  awk -v n="$2" '$0 == "name = \"" n "\"" { f = 1; next }
    f && /^version = / { gsub(/[" ]|version=/, "", $0); sub(/^version=/, ""); print; exit }' "$1" |
    sed 's/^version = //; s/"//g'
}

check_lock() {
  local lock=$1 pkgs tv
  pkgs=$(grep -c '^name = ' "$lock")
  echo "read $lock: $pkgs packages"
  [ "$pkgs" -gt 0 ] || { echo "FAIL: $lock: no packages parsed"; return 1; }
  local rc=0
  local gone
  for gone in rustls-pemfile rustybuzz ttf-parser; do
    if grep -q "^name = \"$gone\"\$" "$lock"; then
      echo "FAIL: $lock still has the $gone package"; rc=1
    fi
  done
  tv=$(lock_version "$lock" time)
  echo "time version in $lock: ${tv:-none}"
  if [ -z "$tv" ]; then
    echo "FAIL: $lock has no time package"; rc=1
  elif [ "$(printf '%s\n0.3.47\n' "$tv" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" != "0.3.47" ]; then
    echo "FAIL: $lock: time $tv is older than 0.3.47"; rc=1
  fi
  local hv name nh=0
  for name in hickory-proto hickory-net; do
    while read -r hv; do
      [ -n "$hv" ] || continue
      nh=$((nh + 1))
      if [ "$(printf '%s\n0.26.1\n' "$hv" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" != "0.26.1" ]; then
        echo "FAIL: $lock: $name $hv is older than 0.26.1"; rc=1
      fi
    done < <(awk -v n="$name" '$0 == "name = \"" n "\"" { f = 1; next }
      f && /^version = / { v = $3; gsub(/"/, "", v); print v; f = 0 }' "$lock")
  done
  echo "hickory packages in $lock: $nh"
  [ "$nh" -gt 0 ] || { echo "FAIL: $lock has no hickory-proto or hickory-net package"; rc=1; }
  return $rc
}

# check_floors FILE: every package of each name below must be at or above its floor;
# a name with no package fails.
check_floors() {
  local lock=$1 rc=0 spec name floor v n
  for spec in rustls:0.23.46 rustls-webpki:0.103.16 webpki-roots:1.0.10 \
              webpki-root-certs:1.0.10 tokio:1.53.3 rustix:1.1.6; do
    name=${spec%%:*}; floor=${spec##*:}; n=0
    while read -r v; do
      [ -n "$v" ] || continue
      n=$((n + 1))
      if [ "$(printf '%s\n%s\n' "$v" "$floor" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" != "$floor" ]; then
        echo "FAIL: $lock: $name $v is older than $floor"; rc=1
      fi
    done < <(awk -v n="$name" '$0 == "name = \"" n "\"" { f = 1; next }
      f && /^version = / { v = $3; gsub(/"/, "", v); print v; f = 0 }' "$lock")
    [ "$n" -gt 0 ] || { echo "FAIL: $lock has no $name package"; rc=1; }
  done
  return $rc
}

# check_npm_floors FILE: every node_modules/<name> entry of an npm lockfile (v3) must be
# at or above its floor; a name with no entry fails.
check_npm_floors() {
  node -e '
    const [file, ...specs] = process.argv.slice(1);
    const lock = JSON.parse(require("fs").readFileSync(file, "utf8"));
    const older = (a, b) => {
      const x = a.split(/[-+]/)[0].split(".").map(Number), y = b.split(".").map(Number);
      for (let i = 0; i < 3; i++) { if ((x[i] || 0) !== y[i]) return (x[i] || 0) < y[i]; }
      return false;
    };
    let rc = 0;
    for (const spec of specs) {
      const i = spec.lastIndexOf(":"), name = spec.slice(0, i), floor = spec.slice(i + 1);
      const keys = Object.keys(lock.packages || {}).filter(
        (k) => k === "node_modules/" + name || k.endsWith("/node_modules/" + name));
      if (keys.length === 0) { console.log("FAIL: " + file + " has no " + name + " package"); rc = 1; }
      for (const k of keys) {
        const v = lock.packages[k].version;
        if (older(v, floor)) {
          console.log("FAIL: " + file + ": " + name + " " + v + " is older than " + floor); rc = 1;
        }
      }
    }
    process.exit(rc);
  ' "$1" happy-dom:21.0.4 vitest:4.1.12 @vitest/mocker:4.1.12
}

# The checks run on the real files.
check_npm_floors package-lock.json || fails=1
check_ignores deny.toml "$EXPECTED_IGNORES" || fails=1
check_lock Cargo.lock || fails=1
check_floors Cargo.lock || fails=1
grep -qE '^rust-version[ \t]*=[ \t]*"1\.88"' crates/common/Cargo.toml \
  || fail "crates/common/Cargo.toml does not declare rust-version = \"1.88\""

# C10: the same check over a fixture with one uncommented ID must report it.
fixture=tests/repo/fixtures/advisories/deny-missing-comment.toml
out=$(check_ignores "$fixture" "$EXPECTED_IGNORES" 2>&1); frc=$?
if [ "$frc" -eq 0 ] || ! echo "$out" | grep -q 'RUSTSEC-2024-0436 has no comment'; then
  fail "the comment check did not report the uncommented ID in $fixture"
  echo "$out"
fi

# C11: a RUSTSEC-2026-0459 comment without sqlx must fail and name the ID.
fixture=tests/repo/fixtures/advisories/deny-0459-no-sqlx.toml
out=$(check_ignores "$fixture" "$EXPECTED_IGNORES" 2>&1); frc=$?
if [ "$frc" -eq 0 ] || ! echo "$out" | grep -q 'RUSTSEC-2026-0459'; then
  fail "the keyword check did not reject the 0459 comment without sqlx in $fixture"
  echo "$out"
fi

# C11: five IDs with correct keywords pass.
fixture=tests/repo/fixtures/advisories/deny-all-correct.toml
out=$(check_ignores "$fixture" "$EXPECTED_IGNORES" 2>&1) \
  || { fail "the keyword check rejected the correct fixture $fixture"; echo "$out"; }

# C5: a RUSTSEC-2026-0459 comment with sqlx but no Expires date must fail and name the ID.
fixture=tests/repo/fixtures/advisories/deny-0459-no-expires.toml
out=$(check_ignores "$fixture" "$EXPECTED_IGNORES" 2>&1); frc=$?
if [ "$frc" -eq 0 ] || ! echo "$out" | grep -q 'RUSTSEC-2026-0459'; then
  fail "the Expires check did not reject the 0459 comment without a date in $fixture"
  echo "$out"
fi

# C6: a past Expires date still passes (format only, no clock comparison).
fixture=tests/repo/fixtures/advisories/deny-0459-expired.toml
out=$(check_ignores "$fixture" "$EXPECTED_IGNORES" 2>&1) \
  || { fail "the Expires check rejected the past-dated fixture $fixture"; echo "$out"; }

# C7: deny-all-correct.toml (C11 above) passes although its other three IDs carry no
# Expires, so only RUSTSEC-2026-0459 and RUSTSEC-2026-0543 need one.

# A RUSTSEC-2026-0543 comment without an Expires date must fail and name the ID.
fixture=tests/repo/fixtures/advisories/deny-0543-no-expires.toml
out=$(check_ignores "$fixture" "$EXPECTED_IGNORES" 2>&1); frc=$?
if [ "$frc" -eq 0 ] || ! echo "$out" | grep -q 'RUSTSEC-2026-0543 comment needs an Expires'; then
  fail "the Expires check did not reject the 0543 comment without a date in $fixture"
  echo "$out"
fi

# C7: rustls 0.23.45 must fail and be named.
fixture=tests/repo/fixtures/advisories/lock-rustls-old.lock
out=$(check_floors "$fixture" 2>&1); frc=$?
if [ "$frc" -eq 0 ] || ! echo "$out" | grep -q 'rustls 0.23.45'; then
  fail "the floor check did not report rustls 0.23.45 in $fixture"
  echo "$out"
fi

# C8: every floor met passes.
fixture=tests/repo/fixtures/advisories/lock-floors-met.lock
out=$(check_floors "$fixture" 2>&1) \
  || { fail "the floor check rejected the met fixture $fixture"; echo "$out"; }

# C9: no rustix package fails with the missing-package message (the bare name would
# also match the fixture path).
fixture=tests/repo/fixtures/advisories/lock-no-rustix.lock
out=$(check_floors "$fixture" 2>&1); frc=$?
if [ "$frc" -eq 0 ] || ! echo "$out" | grep -q 'has no rustix package'; then
  fail "the floor check did not report 'has no rustix package' in $fixture"
  echo "$out"
fi

# npm floors met pass.
fixture=tests/repo/fixtures/advisories/lock-npm-floors-met.json
out=$(check_npm_floors "$fixture" 2>&1) \
  || { fail "the npm floor check rejected the met fixture $fixture"; echo "$out"; }

# No @vitest/mocker entry fails and names it.
fixture=tests/repo/fixtures/advisories/lock-npm-no-mocker.json
out=$(check_npm_floors "$fixture" 2>&1); frc=$?
if [ "$frc" -eq 0 ] || ! echo "$out" | grep -q '@vitest/mocker'; then
  fail "the npm floor check did not report the missing @vitest/mocker in $fixture"
  echo "$out"
fi

# happy-dom 20.14.5 fails and is named with its floor.
fixture=tests/repo/fixtures/advisories/lock-npm-happy-dom-below.json
out=$(check_npm_floors "$fixture" 2>&1); frc=$?
if [ "$frc" -eq 0 ] || ! echo "$out" | grep -q 'happy-dom 20.14.5 is older than 21.0.4'; then
  fail "the npm floor check did not report happy-dom 20.14.5 in $fixture"
  echo "$out"
fi

[ "$fails" -eq 0 ] || exit 1
echo "PASS: advisories ignore list, lockfile and rust-version"
