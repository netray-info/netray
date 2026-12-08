# Intent: quick-netray

Required, and approved before the spec: it agrees the problem, the outcome and the scope first.

## Problem

netray has no `harness-quick` recipe, so every check inside a work block runs the full contract
`just adlc-verify` (repo checks, fmt, workspace clippy, the offline workspace test suite, frontend tests):
about five full runs per code block (Confirm RED per phase, the pre-ok verify in review), and
`harness verify --quick`, Confirm RED and Markdown-only landings fall back to it too. A one-line change to a
leaf crate or a spec file costs the operator and every block a full workspace build and test run.

## Outcome

`just harness-quick <base>` exists in the root justfile, honours harness's contract (exit 0 green,
1 with a first line `harness-quick: refused: <check>`, 2 when it cannot decide) and runs only the checks
the delta from `<base>` to the working tree can affect. Check: `harness verify --quick` after a change to
one module crate runs that crate and its dependants instead of `full contract: …`, a Markdown-only delta
runs only the doc checks, and a deliberately broken test in the delta is refused.

## Scope

- Delta from base to working tree
    committed, uncommitted tracked (deletions, both sides of a rename) and untracked files
    (`git ls-files --others --exclude-standard`).
- Crate-closure selection
    a changed crate selects its own tests and lints plus every workspace crate that depends on it
    (e.g. `crates/model` selects nearly all, `crates/dns` selects dns, web, netray).
- Frontend selection
    a change under the islands package runs the frontend tests and the dist check.
- Doc-only deltas
    Markdown, specs and block records run only the doc checks (`tests/repo` scripts), no cargo.
- Global inputs run everything
    justfile, Cargo.toml/Cargo.lock, package locks, toolchain pin, CI workflows, adlc.toml/harness.toml,
    shared fixtures and config the tests read: the full contract's targets.
- Unknown paths run everything
    a path the map does not know runs the full contract's targets, never nothing.
- Exit codes and plan output
    0/1/2 per harness's contract; refusal names the failing check on its first line.

## Non-goals

- No change to the full contract
    `adlc-verify` and `check` keep what they run; CI keeps the full gate.
- No new test or lint tooling
    no markdown linter, no test parallelizer; the recipe selects existing checks.
- No per-test-file selection
    selection stops at crate granularity (plus netray-ip's explicit test list), not single test files.
- No design-check or acceptance runs
    `design-check` and Playwright stay manual, as today.

## Decisions taken

- Recipe name `harness-quick` with one positional base argument: harness looks it up by name (harness help verify) (agent, to confirm)
- Cargo.toml and Cargo.lock count as global inputs, since harness's own list names only Go lockfiles (agent, to confirm)
- Implementation as a script under `tests/repo/lib/` or `scripts/` called from the justfile, modelled on site-radiant's `scripts/harness-quick.sh` and adlc's closure logic (agent, to confirm)

## Open questions

- Script location: `scripts/harness-quick.sh` makes every edit to it a harness global input (scripts/ is in harness's list), which is the safe default. Recommendation: `scripts/harness-quick.sh`.
- Doc-only deltas run all `tests/repo` scripts or only those that grep the changed path. Recommendation: all `tests/repo` scripts (cheap, seconds), no per-path mapping.
- Clippy on a narrowed run: `-p <crates>` for the selected closure with `--all-features`, accepting that feature unification may differ from the workspace run. Recommendation: per-package clippy, the full gate still runs in CI.

## Affected users and systems

The operator and every agent work block in this repository (faster `harness verify --quick`, Confirm RED,
doc landings). Touches the root justfile and one new script; no crate code, no runtime, no CI change.

## Constraints

- The recipe must never report green on a delta it did not check: unknown paths and global inputs widen to the full targets.
- Offline like the gate (no network, no browser); the GeoIP-gated tests stay as in `test-rust-offline`.
- Runs on macOS and Linux bash (CI-independent, local only).

## Task

Operator decision 2026-12-07: development in every repository must waste less time. This repository has no harness-quick recipe, so every code block runs the full contract about five times (Confirm RED in each phase, the pre-ok verify in review), and harness verify --quick, Confirm RED and Markdown landings fall back to the full contract. Build a recipe harness-quick <base> in the root justfile.

What the recipe must do (harness's contract for it, see harness help verify and GETTING-STARTED.md on harness-quick): check the delta from <base> to the working tree (committed, uncommitted tracked including deletions and both sides of a rename, and untracked files from git ls-files --others --exclude-standard); map each changed path to the narrowest test and lint targets that cover it; run every target when a global input changed (justfile, lockfiles, toolchain pins, CI workflows, harness.toml or adlc.toml, shared config or fixtures the tests read); exit 0 when green, 1 with a first line starting 'harness-quick: refused:' when a check fails, 2 when it cannot decide. Markdown and block files (specs, records) run only the doc checks. A path the map does not know runs the full contract's targets, never nothing. Reference implementation: adlc's justfile recipe harness-quick and internal/quick (the global-input list, the closure over dependants).

Source and figures: ~/.local/state/adlc-speed/m_1206/LOCAL-SCOPE.md (section 9) and repos_all.md beside it; the landed recipes of adlc, pdt (scripts/harness-quick.sh) and site-radiant (scripts/harness-quick.sh) are working models for a Go, a mixed Makefile and a Rust repository.

Write the intent yourself in the template shape (Scope and Non-goals items open with a headline of at most 40 columns) and halt for intent approval; the coordinator shows it to the operator. Never open an AskUserQuestion dialog. Other sessions may work in this repository: resolve rebase conflicts yourself, keeping both sides. Halt and report to speed at every gate.
