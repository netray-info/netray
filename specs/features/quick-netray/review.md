## e91eb6ae..83ed64b6

### Reader

```
COUNTS blockers=0 majors=1 minors=1
LENSES Engineering, Security, Testing
MAJOR | scripts/harness-quick.sh:88 | A Markdown file inside a crate that the crate's own tests read through a CARGO_MANIFEST_DIR-relative path is routed as a doc path, and the reader scan's repo-relative needles never match such a reference, so the recipe exits 0 on a delta the full contract refuses. | Add an untracked `crates/web/tests/fixtures/v1-site/og/NOTES.md`: route() sends it to the doc rule (no crate closure); the needles are `crates/web/tests/fixtures/v1-site/og/NOTES.md` and `crates/web/tests/fixtures/v1-site/og`, and no file under crates/*/tests contains either string (`rg -lF 'crates/web/tests/fixtures/v1-site' crates/*/tests` finds nothing), so only `just test-repo` runs and the recipe exits 0. `just adlc-verify` runs `cargo test --workspace`, where guide_og.rs asserts that this directory holds exactly seven PNGs and fails on the extra file.
MINOR | tests/repo/test_harness_quick_p3_c1.sh:18 | The test writes a file with a predictable, pid-based name into the shared /tmp, outside its mktemp directory. Requirement 14 forbids writing outside that directory, and on macOS a symlink planted at that name would let cp overwrite the file it points to. | Run the test with pid N while `/tmp/.p3c1-main.N` is a symlink to a file the user owns: `cp` follows the symlink and overwrites that file with crates/http/tests/it/main.rs. The C22 nested-TMPDIR guard does not cover this, because the path is hard-coded to /tmp rather than taken from $TMPDIR.
```

```quote scripts/harness-quick.sh:88
        *.md | specs/* | .adlc/* | docs/*)
```

```quote scripts/harness-quick.sh:177
        needles+=(-e "$p")
```

```quote crates/web/tests/it/guide_og.rs:60
    assert_eq!(names(&site().join("og")), seven, "site/og/ listing");
```

```quote crates/web/tests/it/guide_og.rs:28
    Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/v1-site")
```

```quote tests/repo/test_harness_quick_p3_c1.sh:18
cp crates/http/tests/it/main.rs /tmp/.p3c1-main.$$ && cat /tmp/.p3c1-main.$$ > "$T/main.rs" && rm -f /tmp/.p3c1-main.$$
```

Traced and found sound: argument and base validation; NUL-separated delta (renames, deletions, untracked files); routing precedence (global before Markdown, root-only package.json, a non-package crates/<dir> treated as unknown); the closure over dependencies, including cross-crate readers of engine/catalogue and web/tests/fixtures, which are all dependants; the netray-ip split and ADLC-RAN listing against test-rust-offline; the reader-scan target mapping (it/<module>, it/common, main.rs, tests/<stem>.rs with required-features plus testing); skipping targets already in the closure; fail-fast output with the refused line first; and the 0/1/2 exit codes. No src/ unit test or build.rs reads a doc path, so the reader scan's restriction to crates/*/tests misses nothing today.
### Spec reader

COUNTS blockers=0 majors=0 minors=1
REQUIREMENTS met=14 partial=0 missed=0 contradicted=0
MINOR | tests/repo/test_harness_quick_p3_c1.sh:18 | The Phase 3 repo check writes a scratch copy of the `it` main.rs to a fixed `/tmp/.p3c1-main.<pid>` outside its `mktemp -d` clone, a side effect no requirement names and that breaks the "writes only under its mktemp -d" shape the spec sets for the feature's repo check | unrequested side effect; running `bash tests/repo/test_harness_quick_p3_c1.sh` creates and removes `/tmp/.p3c1-main.$$` (hard-coded `/tmp`, not `$tmp` and not `$TMPDIR`)

```quote tests/repo/test_harness_quick_p3_c1.sh:18
cp crates/http/tests/it/main.rs /tmp/.p3c1-main.$$ && cat /tmp/.p3c1-main.$$ > "$T/main.rs" && rm -f /tmp/.p3c1-main.$$
```

```quote specs/features/quick-netray/spec.md:53
14. `tests/repo/test_harness_quick.sh` drives the recipe in a throwaway clone with stubs for `cargo` (passing `metadata` to the real cargo) and `just` (every recipe the script calls) on `PATH` that log their arguments and exit with a code the test sets. The check runs wherever `test-repo` runs, locally, in GitHub CI (`.github/workflows/ci.yml:57`, `just check`) and in the Gitea gate (`.gitea/workflows/adlc-gate.yml:75`): it needs only `git`, `bash`, `just`, `cargo` and `python3` (the script reads `cargo metadata` with `python3 -I`, as other `tests/repo` checks do), writes only under its `mktemp -d`, and commits in the clone with its own identity and signing off (`GIT_CONFIG_COUNT`, as `tests/repo/test_release_guard.sh` does) (agent default, confirmed by operator, 2026-12-08).
```

#### What was traced (requirements met, no finding)

- R1: `justfile` adds `[positional-arguments]` / `harness-quick *args:` / `@bash scripts/harness-quick.sh "$@"`.
- R2: `scripts/harness-quick.sh:12-21` checks argument count first (`one base commit expected`), then empty or missing (`no base commit given`), then `git rev-parse --verify "$base^{commit}"` (`<base> is no commit`); git diff, ls-files, `cargo metadata` and its parse go through `could_not_check` (exit 2, the line on stdout before any other output).
- R3: `git diff --no-renames --name-only -z "$base" --` plus `git ls-files --others --exclude-standard -z`, read with `read -d ''`; no merge base.
- R4: empty delta prints `harness-quick: nothing selected`, exit 0 (lines 38-41).
- R5: the global `case` (lines 78-86) runs first; `package.json` matches only the root path; one `adlc-verify` selection line `global input <first global>`. Traced `Cargo.lock` + `crates/dns/src/lib.rs`: global wins, closure and scan skipped.
- R6: an unmatched path, `crates/loose.txt` (no `crates/*/*` match) and a `crates/<dir>` without `Cargo.toml` or absent from the `cargo metadata` package table go to `unknown path <path>`.
- R7: `*.md | specs/* | .adlc/* | docs/*` add to test-repo and the scan list; `tests/repo/* | tests/acceptance/* | Dockerfile | .dockerignore` add to test-repo only; `*.md` is matched before the islands rule.
- R8: closure over every entry of `dependencies` (all kinds) from `cargo metadata --no-deps`, package dirs from `manifest_path`; crate paths also select test-repo. Traced `crates/store/src/lib.rs`: store, then web and netray.
- R9: fmt, `cargo clippy -p ... --all-features -- -D warnings`, one `cargo test -p ...` without netray-ip (skipped when empty), the two netray-ip lines verbatim from `test-rust-offline`, then `ADLC-RAN` from `git ls-files --cached --others --exclude-standard`, main.rs excluded, only after green tests (`|| return`).
- R10: `crates/web/islands/*` adds test-repo, check-frontend-dist, test-frontend and start dir `crates/web`; a missing bundle fails `just check-frontend-dist` and is reported `refused: check-frontend-dist`, exit 1.
- R11: needles are the path and its parent when the parent holds a `/`; fixed-string `grep -rlF --include='*.rs'` over `crates/*/tests`; targets mapped by `src_path` from `cargo metadata`, filter `<module>::` for `tests/it/<module>[.rs|/...]`, whole target for `common/` and `main.rs`, `--features` = required-features plus `testing` when declared; a package already in the closure is skipped. Traced `crates/email/README.md` to `cargo test -p netray-email --test it --features testing contract_golden::`.
- R12/R13: fixed check names and run order; output buffered; on failure `harness-quick: refused: <check>` first (reader-scan runs reported as `test`), then selection lines and output, exit 1; on success selection lines then output, exit 0.
- R14: `tests/repo/test_harness_quick.sh` clones into `mktemp -d`, logging `just`/`cargo` stubs with per-recipe exit codes, `cargo metadata` passed to the real cargo, `GIT_CONFIG_COUNT` identity and signing off, nested no-identity run with `commit.gpgsign=true` (C22).
- Phases: no `bug.md`; Phase 1 and Phase 2 have scenarios whose THEN names the first output line and exit code; Phase 3's scenarios name the `cargo test` commands the recipe launches (its effect on the system), so no phase-shape finding. No phase carries **Spike:** or **After:**.

### Refutation

F1 | scripts/harness-quick.sh:88 | CONFIRMED — `*.md` matches before `crates/*/*`, so crates/web/tests/fixtures/v1-site/og/NOTES.md is a doc path with no crate closure; needles are repo-relative while guide_og.rs:28 reads the dir via CARGO_MANIFEST_DIR.join("tests/fixtures/v1-site") and line 60 asserts the exact og listing, so no hit and exit 0 — confidence 9 — fix wrong: route a path under an existing crates/<c>/ to the crate closure (test the crates/*/* rule before the doc rule, keep doc_paths for it too) rather than widening needles — class: non-Rust files inside a crate dir that crate tests read by manifest-relative path; neighbours: crates/web/tests/fixtures/** non-md extra file (e.g. .txt/.png) already goes to crate closure; a .md under crates/web/templates/pages/guides read via include_str!; crates/web/compare.toml-style data read by manifest path; README.md in crate dir — new

### Calibration

F1 · CONFIRMED · 9 · held · `touch crates/web/tests/fixtures/v1-site/og/NOTES.md; bash <harness-quick.sh truncated before run, printing selected> HEAD` → `SELECTED test-repo` only; `rg -lF 'crates/web/tests/fixtures/v1-site' crates/*/tests` finds nothing; guide_og.rs:60 asserts the exact og listing

### Findings

F1 | MAJOR | scripts/harness-quick.sh:88 | non-Rust files inside a crate dir that crate tests read through a manifest-relative path | open

### Roll call

P03 | absence — sg/rg for status enums and codenames: range touches no Rust, templates or API serializers (git diff --name-only e91eb6ae..83ed64b6 has no crates/ path)
P10 | absence — no check or scoring path changed in the range (no crates/ diff)
P12 | absence — no reqwest builder or engine module call added (no crates/ diff)
P13 | absence — no limiter setup or route changed (no crates/ diff)
P18 | absence — no reqwest::Client construction or config struct added (no crates/ diff)
P26 | absence — no new check ID in the range (no crates/ diff)
P35 | absence — no specs/rules/ file changed in the range
P36 | absence — git diff --stat shows no generated file changed (only scripts/harness-quick.sh, justfile, tests/repo, specs/features)
P40 | absence — no module added or removed; no crates/ diff

### Minors

M1 | tests/repo/test_harness_quick_p3_c1.sh:18 | The test writes a file with a predictable, pid-based name into the shared /tmp, outside its mktemp directory (reported by both readers, merged) | deferred quick-netray/review-2

### Resume (operator answer, 2026-12-08)

F1: coder spawn succeeded on retry; the fix (nested crate *.md also selects the crate closure, spec R7/R8 amended, tests/repo/test_harness_quick_review_f1.sh) is staged but uncommitted: the auto-mode classifier refused the commit twice. Per the operator answer, F1 deferred as follow-up block quick-netray/review-3. harness verify --quick: first run refuted by a SIGPIPE flake in tests/repo/test_spectrum_module.sh (outside the range, green alone), rerun verified.

## 512fe99b..15e0bbdd

Round: 2 (re-review of the F1 fix commit 15e0bbdd, per the operator answer relayed 2026-12-08). Reader effort: medium.

### Reader

COUNTS blockers=0 majors=0 minors=0
LENSES Engineering, Testing

Traced the new `crates/*/*/*.md` branch of `route()` in scripts/harness-quick.sh (bash `case` `*` crosses `/`, so it needs two slashes after `crates/<dir>`) for every asked delta and found it sound: (2) `crates/web/tests/fixtures/v1-site/og/NOTES.md` is a doc path and selects test-repo plus the netray-web closure (netray-web, netray), covering `guide_og.rs`'s exact listing of `og/`; (3) a `.txt`/`.png` under `crates/web/tests/fixtures/` takes the unchanged `crates/*/*` branch and selects the same closure; (4) a `.md` under `crates/web/templates/pages/guides/` now selects the netray-web closure, a superset of the previous reader-scan selection; (5) `crates/web/compare.toml` takes `crates/*/*` and selects the netray-web closure; (6) `crates/dns/README.md` does not match `crates/*/*/*.md` and stays doc-only, and no crate includes a crate-root Markdown file (`include_str!`/`doc = include_str!` search empty) or reads one from a test, so doc-only misses no reader. The new test test_harness_quick_review_f1.sh can fail: without the change NOTES.md produces no reader-scan hit (guide_og.rs names `tests/fixtures/v1-site`, not the `crates/web/...` needle), so no `cargo test -p netray-web` is logged, and `crates/ip/data/README.md` would log no `cargo test -p netray-ip --lib`.
### Spec reader

skipped: re-review over fix commits (correctness reader only)

### Findings


### Roll call

P03 | absence — sg *Status/*Verdict enums; rg -i lens|prism|tlsight|spectra|beacon in templates/API — range touches only scripts/harness-quick.sh, specs, tests/repo; no enums, templates or serializers
P10 | absence — follow error/timeout branches to verdict — no check or scoring path changed (scripts/harness-quick.sh:88-101 is test routing)
P12 | absence — sg reqwest builders / engine module calls — none added or changed in range
P13 | absence — limiter setup of serve — not touched; no route added
P18 | absence — sg reqwest::Client outside fetch.rs; test_config_strict.sh — no Client constructions or config structs in range
P26 | absence — rg new check IDs — no check ID added
P35 | convergence — new behavior in harness-quick.sh:91-100 arrives with tests/repo/test_harness_quick_review_f1.sh (cases for web fixture md, ip data md, crate-root README); no specs/rules change
P36 | absence — git diff --stat 512fe99b..15e0bbdd: 3 files (harness-quick.sh, spec.md, one test); no generated artefact changed
P40 | absence — git diff --stat: no module added or removed, engine crate untouched

### Summary

Before refutation 0/0/0, after 0/0/0 (reader 0/0/0; spec reader skipped: re-review over fix commits). verified 0, held 0. Roll call: 9 answered, 1 convergence (P35), 0 divergence, 8 absence. harness verify --quick: verified.
