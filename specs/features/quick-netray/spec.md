# Spec: quick-netray — a harness-quick recipe for netray

Status: Done
Created: 2026-12-08
Finished: 2026-12-08

## Goal

`just harness-quick <base>` exists in the root justfile and, over the delta from `<base>` to the
working tree, runs only the checks that delta can affect: the changed crates and their workspace
dependants for a Rust change, the frontend checks for an islands change, `test-repo` plus the Rust
tests whose source names the changed path for a Markdown or block-file change, and the full contract
`just adlc-verify` for a global input or a path the map does not know. It exits 0 when every selected
check passed, 1 with a first line `harness-quick: refused: <check>` when one failed, and 2 with a first
line `harness-quick: could not check: <what>` when it cannot decide.

## Non-goals

- No change to the full contract: `adlc-verify` and `check` keep what they run, CI keeps `just check`.
- No new test or lint tooling: no markdown linter, no test parallelizer.
- No per-test-file selection for code changes: a code change selects whole crates; only the Markdown reader scan picks single test targets.
- No design-check or Playwright runs: both stay manual.
- No `--plan` mode: the selection is printed as it runs.

## Context and constraints

- The contract is `just adlc-verify` (`adlc.toml:4-5`): `test-repo check-frontend-dist fmt-check clippy test-rust-offline test-frontend` (`justfile:10`).
- `test-rust-offline` (`justfile:48-55`) runs `cargo test --workspace --exclude netray-ip`, `cargo test -p netray-ip --lib`, `cargo test -p netray-ip --features testing --test module --test module_data --test module_ua --test module_v3 --test contract_status --test evidence`, then prints one `ADLC-RAN <path>` line per `crates/*/tests/it/**.rs` except `main.rs`.
- `clippy` is `cargo clippy --workspace --all-features -- -D warnings` (`justfile:45-46`); `fmt-check` is `cargo fmt --all -- --check` (`justfile:42-43`); `test-frontend` is `npm test --workspaces --if-present` (`justfile:74-75`); `check-frontend-dist` checks `crates/web/islands/dist/islands.js` exists (`justfile:35-40`); `test-repo` runs every `tests/repo/test_*.sh` (`justfile:24-32`).
- harness's contract for the recipe (`harness help verify`): one positional argument, the receipt commit; exit 0 passes, exit 1 is refused and harness reports the `harness-quick: refused:` line or the first output line, any other exit makes harness run the full contract. harness itself sends deltas with `justfile`, `adlc.toml`, `harness.toml`, `scripts/`, `.github/workflows/`, `.gitea/workflows/` to the full contract, but not `Cargo.toml`/`Cargo.lock`.
- Workspace: `members = ["crates/*"]` (`Cargo.toml:2`). Internal edges: engine, store → model; dns, email, http, tls, ip → model, engine, common; web → common, model, engine, store and the five modules; netray → everything (`crates/*/Cargo.toml`). A repo check over Cargo dependencies reads `cargo metadata`, never the TOML text (`CLAUDE.md`).
- Module crates' integration tests need `testing` (`crates/{dns,email,http,tls,ip}/Cargo.toml` `[[test]] required-features`); the workspace run gets it through the dev-dependencies of netray and netray-web (`crates/netray/Cargo.toml:30-35`, `crates/web/Cargo.toml:63-67`). netray-common's targets need `enrichment`, `prometheus`, `fetch` (`crates/common/Cargo.toml:96-126`).
- Shared inputs outside one crate: `tests/fixtures/contracts/` (read by dns, email, http, ip, tls, netray, web tests and compiled into http, tls, ip, netray), `tests/acceptance/fixtures/history/` (engine and web tests), `specs/sdd/v2.md` (web `tests/it/openapi_sdd.rs:55`, `tests/it/api_dns_document.rs:52`, the only Markdown readers among Rust tests).
- `crates/web` embeds `islands/dist/islands.js` (`crates/web/src/pages/assets.rs:30`, gitignored) and its tests read `islands/src/*.ts` and `islands/test/fixtures/` (`crates/web/tests/it/result_islands_gate.rs:30`, `stream_wire.rs:18`).
- Working models: adlc `justfile:165-171` and `internal/quick` (global list, closure, reader scan, output lines `harness-quick: refused: …`, `harness-quick: could not check: …`, `harness-quick: nothing selected`); pdt `scripts/harness-quick.sh` (`[positional-arguments]` recipe, reader scan with parent directory of at least two components, buffered output with the refused line first).
- Repo-check pattern for driving a recipe against a crafted delta: throwaway clone with an EXIT trap (`tests/repo/test_release_guard.sh:8-37`). No PATH-stub helper exists.
- `tests/repo/*` read `git ls-files`: stage new files first (`CLAUDE.md`).

## Requirements

1. The root justfile has a recipe `harness-quick` with `[positional-arguments]` that runs `bash scripts/harness-quick.sh "$@"` (operator, 2026-12-08).
2. With no argument or an empty one the recipe exits 2 and its first line is `harness-quick: could not check: no base commit given`; with an argument that is not a commit it exits 2 and its first line is `harness-quick: could not check: <base> is no commit`; more than one argument exits 2 with `harness-quick: could not check: one base commit expected`; any other failure to read git or `cargo metadata` exits 2 with a first line that starts `harness-quick: could not check: ` (agent default, confirmed by operator, 2026-12-08).
3. The delta is every path of `git diff --no-renames --name-only <base> --` (committed and uncommitted tracked changes, deletions, both sides of a rename) plus every path of `git ls-files --others --exclude-standard`, both read NUL-separated (`-z`) so a path with spaces stays one path; the diff runs against `<base>` as given, never its merge base (agent default, confirmed by operator, 2026-12-08).
4. An empty delta prints `harness-quick: nothing selected` and exits 0.
5. A delta holding a global input runs `just adlc-verify` once and no narrowed check, with the reason `global input <path>`. Global inputs, matched before every other rule so a global path that is also Markdown is global: `justfile`, `Cargo.toml`, `Cargo.lock`, the root `package.json` and `package-lock.json` (a nested one follows its directory's rule), `rust-toolchain.toml`, `deny.toml`, `adlc.toml`, `harness.toml`, and every path under `scripts/`, `.cargo/`, `.github/workflows/`, `.gitea/workflows/`, `tests/fixtures/`, `tests/acceptance/fixtures/` (agent default, confirmed by operator, 2026-12-08).
6. A delta path no rule of requirements 5, 7, 8 or 10 covers runs `just adlc-verify` with the reason `unknown path <path>`, never nothing. A path under `crates/<dir>/` whose `<dir>` is no workspace package (a deleted crate, a file directly under `crates/`) is unknown (agent default, confirmed by operator, 2026-12-08).
7. A doc path selects `just test-repo` and the reader scan of requirement 11. Doc paths: every `*.md` file anywhere, and every path under `specs/`, `.adlc/`, `docs/`. A `*.md` file below a subdirectory of a workspace crate (`crates/<dir>/<sub>/…/*.md`, outside `crates/web/islands/`) is a doc path and also selects that crate under requirement 8; a `*.md` file directly at a crate root (`crates/<dir>/README.md`) is a doc path only. A path under `tests/repo/`, `tests/acceptance/` (outside its `fixtures/`), `Dockerfile` and `.dockerignore` select `just test-repo` only; a `*.md` file under `tests/acceptance/` or `crates/web/islands/` follows the Markdown rule, not requirement 10 (agent default, confirmed by operator, 2026-12-08).
8. A non-Markdown path under `crates/<dir>/` (outside `crates/web/islands/`), and a `*.md` path below a subdirectory of `crates/<dir>/` (requirement 7), selects `just test-repo` (the repo checks read `crates/`) and the workspace package at `crates/<dir>` and every workspace package that depends on it, transitively, over normal, dev and build dependencies, read from `cargo metadata --format-version 1 --no-deps`, mapping a package to its directory by `manifest_path` (agent default, confirmed by operator, 2026-12-08).
9. A selected package set runs, in order and stopping at the first failure: `cargo fmt --all -- --check`; `cargo clippy -p <each selected package> --all-features -- -D warnings` (operator, 2026-12-08); one `cargo test` over every selected package except netray-ip, skipped when that set is empty; when netray-ip is selected, `cargo test -p netray-ip --lib` and the `--features testing` line of `test-rust-offline`. After a green test run it prints one `ADLC-RAN <path>` line per `crates/<dir>/tests/it/**.rs` except `main.rs` of each selected package, listed from `git ls-files` plus untracked files (agent default, confirmed by operator, 2026-12-08).
10. A path under `crates/web/islands/` selects `just test-repo`, `just check-frontend-dist`, `just test-frontend` and the package set of requirement 8 for netray-web. A missing `islands/dist/islands.js` is refused as `check-frontend-dist`, never exit 2 (agent default, confirmed by operator, 2026-12-08).
11. The reader scan: for each doc path, the needles are the path itself and its parent directory when that directory has at least two components (`specs/sdd`, not `specs`). Every file under `crates/*/tests/` with a `.rs` extension whose text contains a needle as a fixed string (over-selection accepted) selects one test target, its name taken from the `cargo metadata` targets of the package, built with the target's `required-features` plus `testing` when the package declares that feature (the `it` targets of the module crates import their `testing` module): `tests/<stem>.rs` runs `cargo test -p <package> --test <stem>`; `tests/it/<module>.rs` or `tests/it/<module>/…` runs `cargo test -p <package> --test it <module>::`; a hit in `tests/it/common/` or `tests/it/main.rs` runs `cargo test -p <package> --test it`. A target whose package is already selected under requirement 8 is not run again (operator, 2026-12-08; needle rule agent default, confirmed by operator, 2026-12-08).
12. Before running, each selected check prints `harness-quick: <check> selected: <reason>`. Check names: `adlc-verify`, `test-repo`, `check-frontend-dist`, `test-frontend`, `fmt`, `clippy`, `test`; the run order is `test-repo`, `check-frontend-dist`, `test-frontend`, `fmt`, `clippy`, `test`, then the reader-scan targets (each named `test`). A global input prints one selection line naming the first global path (agent default, confirmed by operator, 2026-12-08). Check output is buffered: on the first failing check the script stops, prints `harness-quick: refused: <check>` as its first line, then the selection lines and the buffered output, and exits 1 (agent default, confirmed by operator, 2026-12-08).
13. When every selected check passed, the script prints the selection lines and the check output and exits 0.
14. `tests/repo/test_harness_quick.sh` drives the recipe in a throwaway clone with stubs for `cargo` (passing `metadata` to the real cargo) and `just` (every recipe the script calls) on `PATH` that log their arguments and exit with a code the test sets. The check runs wherever `test-repo` runs, locally, in GitHub CI (`.github/workflows/ci.yml:57`, `just check`) and in the Gitea gate (`.gitea/workflows/adlc-gate.yml:75`): it needs only `git`, `bash`, `just`, `cargo` and `python3` (the script reads `cargo metadata` with `python3 -I`, as other `tests/repo` checks do), writes only under its `mktemp -d`, and commits in the clone with its own identity and signing off (`GIT_CONFIG_COUNT`, as `tests/repo/test_release_guard.sh` does) (agent default, confirmed by operator, 2026-12-08).

## Phases

## Phase 1 — Walking skeleton: delta, global and doc routing, exit codes

**Depends on:** none
**Requirements:** 1, 2, 3, 4, 5, 6, 7, 12, 13, 14

The recipe and script read the delta, send global inputs and unknown paths to `just adlc-verify`, send doc and repo-check paths to `just test-repo`, and answer 0, 1 or 2 with the selection and refused lines; the repo check drives it against a throwaway clone with stubs.

### Test Scenarios

GIVEN a clone whose working tree equals the base WHEN `just harness-quick <base>` runs THEN it prints `harness-quick: nothing selected` and exits 0.
GIVEN no argument WHEN `just harness-quick` runs THEN the first line is `harness-quick: could not check: no base commit given` and it exits 2.
GIVEN the argument `nosuchref` WHEN the recipe runs THEN the first line is `harness-quick: could not check: nosuchref is no commit` and it exits 2.
GIVEN a delta with a changed `Cargo.lock` and a changed `crates/dns/src/lib.rs` WHEN the recipe runs THEN the stub log shows `just adlc-verify` once and no `cargo test`, and the output names `global input Cargo.lock`.
GIVEN a delta with only a new untracked file `LICENSE.extra` WHEN the recipe runs THEN `just adlc-verify` runs with the reason `unknown path LICENSE.extra`.
GIVEN a delta that only edits `CONTRIBUTING.md` WHEN the recipe runs THEN `just test-repo` runs, no cargo build, test or clippy runs, and it exits 0.
GIVEN a delta that only deletes `docs/ip-enrichment.md` WHEN the recipe runs THEN `just test-repo` runs (deletions count).
GIVEN a delta that only renames `specs/rules/a.md` to `specs/rules/b.md` WHEN the recipe runs THEN both paths appear in the selection reasons.
GIVEN a delta that only edits `tests/repo/test_verbs.sh` WHEN the recipe runs THEN `just test-repo` runs and no reader scan and no cargo runs.
GIVEN the `adlc-verify` stub exits 1 WHEN the recipe runs on a global input THEN the first line is `harness-quick: refused: adlc-verify` and it exits 1.
GIVEN the `test-repo` stub exits 0 WHEN the recipe runs on a Markdown-only delta THEN it exits 0 and prints no refused line.
GIVEN a clone with no global git identity and `commit.gpgsign=true` in the environment WHEN `tests/repo/test_harness_quick.sh` runs THEN it passes and leaves no file outside its temp directory.

## Phase 2 — Crate closure and frontend selection

**Depends on:** Phase 1
**Requirements:** 8, 9, 10

A Rust change runs fmt, per-package clippy and one cargo test over the changed crate and its workspace dependants; an islands change adds the frontend checks.

### Test Scenarios

GIVEN a delta that edits `crates/dns/src/lib.rs` WHEN the recipe runs THEN the stub log shows `just test-repo`, `cargo fmt --all -- --check`, clippy with `-p netray-dns -p netray-web -p netray --all-features`, and one `cargo test` over exactly those three packages, and no `just adlc-verify`.
GIVEN a delta that edits `crates/store/src/lib.rs` WHEN the recipe runs THEN the selected packages are exactly netray-store, netray-web and netray, and netray-dns is not tested.
GIVEN a delta that edits `crates/model/src/lib.rs` WHEN the recipe runs THEN netray-ip is selected and runs as `cargo test -p netray-ip --lib` plus the `--features testing` line, and the main `cargo test` excludes netray-ip.
GIVEN a delta that edits `crates/dns/src/lib.rs` WHEN the recipe runs THEN netray-ip is not tested (the neighbour of the netray-ip rule).
GIVEN a delta that edits `crates/dns/README.md` only WHEN the recipe runs THEN no crate is selected under the closure rule; only `test-repo` and the reader scan run.
GIVEN the clippy stub exits 1 WHEN the recipe runs on a dns change THEN the first line is `harness-quick: refused: clippy`, no `cargo test` ran, and it exits 1.
GIVEN a green dns change WHEN the recipe runs THEN the output holds one `ADLC-RAN` line for each non-`main.rs` file under `crates/dns/tests/it/` and `crates/web/tests/it/`, and none for `crates/email/tests/it/`.
GIVEN a delta that edits `crates/web/islands/src/x.ts` WHEN the recipe runs THEN `just test-repo`, `just check-frontend-dist`, `just test-frontend` and a cargo test over netray-web and netray run, and `just adlc-verify` does not.

## Phase 3 — Markdown reader scan

**Depends on:** Phase 1
**Requirements:** 11

A Markdown or block-file change also runs the Rust test targets whose source names the path or its parent directory.

### Test Scenarios

GIVEN a delta that edits `specs/sdd/v2.md` WHEN the recipe runs THEN the stub log shows `cargo test -p netray-web --test it openapi_sdd::` and `cargo test -p netray-web --test it api_dns_document::` besides `just test-repo`.
GIVEN a delta that edits `specs/rules/workflow-rules.md`, which no Rust test names WHEN the recipe runs THEN only `just test-repo` runs (the parent `specs/rules` is named by no test).
GIVEN a delta that edits `README.md` at the root WHEN the recipe runs THEN the needle is `README.md` alone and no parent-directory needle (`.`) is scanned.
GIVEN a delta that edits `specs/sdd/v2.md` and `crates/web/src/lib.rs` WHEN the recipe runs THEN netray-web's tests run once in the closure run and no separate `--test it openapi_sdd::` run follows.
GIVEN a delta that only edits `crates/email/README.md`, whose parent `crates/email` is named in `crates/email/tests/it/contract_golden.rs` WHEN the recipe runs THEN the stub log shows `cargo test -p netray-email --test it --features testing contract_golden::`.
GIVEN a doc path named by a `tests/<stem>.rs` target with `required-features = ["testing"]` WHEN the recipe runs THEN that target runs as `cargo test -p <package> --test <stem> --features testing`.

## Decision log

- Script at `scripts/harness-quick.sh`, called through a `[positional-arguments]` recipe, over a justfile-only recipe: every edit to the script is a harness global input (operator, 2026-12-08).
- `Cargo.toml` and `Cargo.lock` are global inputs over closure-only routing: harness's own list names only Go lockfiles (operator, 2026-12-08).
- Narrowed clippy per package with `--all-features` over workspace clippy: the full gate still runs in CI (operator, 2026-12-08).
- A Markdown change runs all `tests/repo` scripts plus the Rust tests whose source names the changed path or its parent directory, over `test-repo` alone (operator, 2026-12-08).
- Global list of requirement 5 adds `package.json`, `package-lock.json`, `rust-toolchain.toml`, `deny.toml`, `.cargo/`, `tests/fixtures/`, `tests/acceptance/fixtures/` to harness's list over a narrower list: each is read by many crates or by the toolchain (agent default, confirmed by operator, 2026-12-08).
- Global input and unknown path run `just adlc-verify` itself over listing every target: one definition of "everything", the contract (agent default, confirmed by operator, 2026-12-08).
- Doc and repo-check routing of requirement 7 (`*.md`, `specs/`, `.adlc/`, `docs/` with reader scan; `tests/repo/`, `tests/acceptance/` outside fixtures, `Dockerfile`, `.dockerignore` to `test-repo` only) over sending them to the full contract: the repo checks are what reads them (agent default, confirmed by operator, 2026-12-08).
- Closure over normal, dev and build dependencies from `cargo metadata` over normal dependencies only: dev-dependencies carry the `testing` feature into module crates (agent default, confirmed by operator, 2026-12-08).
- One `cargo test` over the selected set, netray-ip through the `test-rust-offline` lines, over one `cargo test -p` per package: feature unification matches the workspace run, and netray-ip stays offline (agent default, confirmed by operator, 2026-12-08).
- `ADLC-RAN` lines for the selected packages' `tests/it` files, mirroring `test-rust-offline` (agent default, confirmed by operator, 2026-12-08).
- islands changes add netray-web's closure, over frontend checks alone: web tests read `islands/src` and the bundle (agent default, confirmed by operator, 2026-12-08).
- Reader-scan needle rule (path, plus parent directory of at least two components; test files under `crates/*/tests/` only) over every ancestor directory: pdt's working rule, `specs` alone would match nearly every test (agent default, confirmed by operator, 2026-12-08).
- Fail fast with buffered output and the refused line first over running every check: the recipe exists to save time, harness reads the first line (agent default, confirmed by operator, 2026-12-08).
- Precedence and edges from the dry run: global before Markdown, root-only `package.json`/lock, NUL-separated delta, diff against `<base>` as given, extra or empty arguments exit 2, a non-package `crates/<dir>` is unknown (agent default, confirmed by operator, 2026-12-08).
- Package mapping by `manifest_path`, an empty non-ip test set skipped, `ADLC-RAN` files from `git ls-files` plus untracked (agent default, confirmed by operator, 2026-12-08).
- A missing islands bundle is a refusal (`check-frontend-dist`), not "could not check": `just adlc-setup` fixes it (agent default, confirmed by operator, 2026-12-08).
- Fixed check names and run order of requirement 12; a global delta prints one selection line (agent default, confirmed by operator, 2026-12-08).
- Reader-scan target names from `cargo metadata`, fixed-string match with over-selection accepted (agent default, confirmed by operator, 2026-12-08).
- `.adlc/measurements/*.jsonl` stay doc paths (they run `test-repo`) over dropping block files: the task asks block files to run the doc checks (agent default, confirmed by operator, 2026-12-08).
- Repo check in a throwaway clone with logging stubs over running real cargo: selection is checked in seconds, the real checks stay the contract's job (agent default, confirmed by operator, 2026-12-08).
- BLOCKER specs/features/quick-netray/spec.md:50 "Requirement 11 runs a reader-scan hit under `tests/it/` as `cargo test -p <package> --test it <module>::` with no features. The `it` targets of netray-email and netray-dns import their `#[cfg(feature = "testing")]` module, so a Markdown-only delta whose path one of those files names is refused (exit 1, `harness-quick: refused: test`) even though the full contract passes.": fixed by building reader-scan targets with their required-features plus `testing` when the package declares it, with a netray-email scenario (agent default, confirmed by operator, 2026-12-08)
- BLOCKER specs/features/quick-netray/spec.md:47 "A path under `crates/<dir>/` (and, by requirement 10, under `crates/web/islands/`) never selects `test-repo`, yet 41 of the `tests/repo/test_*.sh` scripts the contract runs read `crates/`. The recipe therefore exits 0 on deltas the full contract refuses, and per `harness help verify` an exit 0 under `--quick` writes a receipt extension that the gate reads like finish's.": fixed by requirements 8 and 10 also selecting `just test-repo`, as the tree readers of the adlc and pdt models do (agent default, confirmed by operator, 2026-12-08)
- The new repo check runs in GitHub CI and the Gitea gate: requirement 14 names both runners and what the check needs there (reading MAJOR, agent default, confirmed by operator, 2026-12-08).
- Approved through grant quick-netray/grant-3: "approve and confirm all" (operator via speed, 2026-12-08) to "approve specs/features/quick-netray/spec.md as Ready for Implementation, or revise it"
- Review F1 (e91eb6ae..83ed64b6): a nested *.md inside a crate also selects the crate closure, since crate tests read their fixtures by manifest-relative path the reader scan cannot match; crate-root Markdown stays doc-only (agent default, pending confirmation, 2026-12-08).

## Open decisions

none

## Out of scope

- harness's own `--quick` conditions and global list: harness (`harness help verify`).
- The full gate and CI: `justfile` `adlc-verify`/`check`, `.github/workflows/ci.yml`.
- GeoIP-dependent tests: `just test-rust` with `crates/ip/data/GeoLite2-City.mmdb`.
