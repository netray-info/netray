# Report: quick-netray

## Phase 1 — Walking skeleton: delta, global and doc routing, exit codes

### Criteria

| id | criterion | status | test file |
|---|---|---|---|
| C1 | R1: root justfile recipe `harness-quick` with `[positional-arguments]` runs `bash scripts/harness-quick.sh "$@"` | green | tests/repo/test_harness_quick.sh |
| C2 | R2: no, empty, non-commit or two arguments exit 2 with the `harness-quick: could not check: ` first lines; any other git or cargo metadata failure exits 2 with that prefix | green | tests/repo/test_harness_quick.sh |
| C3 | R3: delta is `git diff --no-renames --name-only <base>` plus untracked non-ignored files, NUL-separated, against base as given | green | tests/repo/test_harness_quick.sh |
| C4 | R4: empty delta prints `harness-quick: nothing selected` and exits 0 | green | tests/repo/test_harness_quick.sh |
| C5 | R5: a global input runs `just adlc-verify` once and no narrowed check, reason `global input <path>`, matched before every other rule | green | tests/repo/test_harness_quick.sh |
| C6 | R6: a path no rule covers runs `just adlc-verify` with reason `unknown path <path>`; `crates/<dir>/` with no workspace package is unknown | green | tests/repo/test_harness_quick.sh |
| C7 | R7: doc paths select `just test-repo`; tests/repo, tests/acceptance outside fixtures, Dockerfile and .dockerignore select `just test-repo` only | green | tests/repo/test_harness_quick.sh |
| C8 | R12: each selected check prints `harness-quick: <check> selected: <reason>` in run order; first failing check stops, prints `harness-quick: refused: <check>` first, then selection lines and buffered output, exits 1 | green | tests/repo/test_harness_quick.sh |
| C9 | R13: all selected checks pass: selection lines and check output, exit 0 | green | tests/repo/test_harness_quick.sh |
| C10 | R14: the repo check drives the recipe in a throwaway clone with logging stubs for cargo and just, own identity, signing off, writes only under its mktemp dir | already_implemented | tests/repo/test_harness_quick.sh |
| C11 | S: working tree equals base: `harness-quick: nothing selected`, exit 0 | green | tests/repo/test_harness_quick.sh |
| C12 | S: no argument: first line `harness-quick: could not check: no base commit given`, exit 2 | green | tests/repo/test_harness_quick.sh |
| C13 | S: argument `nosuchref`: first line `harness-quick: could not check: nosuchref is no commit`, exit 2 | green | tests/repo/test_harness_quick.sh |
| C14 | S: changed Cargo.lock and crates/dns/src/lib.rs: stub log shows `just adlc-verify` once and no `cargo test`, output names `global input Cargo.lock` | green | tests/repo/test_harness_quick.sh |
| C15 | S: only new untracked `LICENSE.extra`: `just adlc-verify` runs with reason `unknown path LICENSE.extra` | green | tests/repo/test_harness_quick.sh |
| C16 | S: only `CONTRIBUTING.md` edited: `just test-repo` runs, no cargo build, test or clippy, exit 0 | green | tests/repo/test_harness_quick.sh |
| C17 | S: only `docs/ip-enrichment.md` deleted: `just test-repo` runs | green | tests/repo/test_harness_quick.sh |
| C18 | S: only rename `specs/rules/a.md` to `specs/rules/b.md`: both paths appear in the selection reasons | green | tests/repo/test_harness_quick.sh |
| C19 | S: only `tests/repo/test_verbs.sh` edited: `just test-repo` runs, no reader scan, no cargo | green | tests/repo/test_harness_quick.sh |
| C20 | S: adlc-verify stub exits 1 on a global input: first line `harness-quick: refused: adlc-verify`, exit 1 | green | tests/repo/test_harness_quick.sh |
| C21 | S: test-repo stub exits 0 on a Markdown-only delta: exit 0, no refused line | green | tests/repo/test_harness_quick.sh |
| C22 | S: no global git identity and `commit.gpgsign=true` in the environment: the repo check passes and leaves no file outside its temp dir | green | tests/repo/test_harness_quick.sh |

### Runs

| group | coder runs | green by | tokens | seconds |
|---|---|---|---|---|
| G1 | 1 | sonnet | 22892 | 28 |
| G2 | 1 | sonnet | 26944 | 62 |

### Reader

`specs/features/quick-netray/reader.p1.md`: 0 BLOCKER, 1 AMENDMENT, 1 DEFERRED, 0 NIT.

- DEFERRED `quick-netray/review-1`: a Markdown-only edit of `specs/sdd/v2.md` runs only `test-repo` while `crates/web/tests/it/openapi_sdd.rs` reads it; Phase 3's reader scan covers it.
- AMENDMENT (phase 2, applied): requirement 7 now says a `*.md` file under `crates/web/islands/` follows the Markdown rule, not requirement 10.

### Behavioural verification

```
$ just harness-quick
harness-quick: could not check: no base commit given
exit=2
$ just harness-quick nosuchref
harness-quick: could not check: nosuchref is no commit
exit=2
$ just harness-quick HEAD HEAD
harness-quick: could not check: one base commit expected
exit=2
```

Routing paths (global, unknown, doc, refused, pass) are verified by `tests/repo/test_harness_quick.sh` against stubs; a real global-input run would be the full contract.

## Phase 2 — Crate closure and frontend selection

### Criteria

| id | criterion | status | test file |
|---|---|---|---|
| C1 | R8: a non-Markdown path under crates/<dir>/ (outside crates/web/islands/) selects just test-repo and the package at crates/<dir> plus its transitive workspace dependants (normal, dev, build), from cargo metadata --no-deps by manifest_path | green | tests/repo/test_harness_quick_p2_c1.sh |
| C2 | R9: selected packages run fmt --all --check, clippy -p each --all-features -D warnings, one cargo test over all but netray-ip (skipped when empty), netray-ip as --lib plus the --features testing line; stop at first failure; after green tests one ADLC-RAN line per tests/it .rs except main.rs of each selected package | green | tests/repo/test_harness_quick_p2_c2.sh |
| C3 | R10: a path under crates/web/islands/ selects test-repo, check-frontend-dist, test-frontend and the netray-web package set; a missing islands dist is refused as check-frontend-dist, never exit 2 | green | tests/repo/test_harness_quick_p2_c3.sh |
| C4 | S: crates/dns/src/lib.rs edited: test-repo, fmt, clippy -p netray-dns -p netray-web -p netray --all-features, one cargo test over exactly those three, no adlc-verify | green | tests/repo/test_harness_quick_p2_c4.sh |
| C5 | S: crates/store/src/lib.rs edited: selected packages exactly netray-store, netray-web, netray; netray-dns not tested | green | tests/repo/test_harness_quick_p2_c5.sh |
| C6 | S: crates/model/src/lib.rs edited: netray-ip runs as cargo test -p netray-ip --lib plus the --features testing line; main cargo test excludes netray-ip | green | tests/repo/test_harness_quick_p2_c6.sh |
| C7 | S: crates/dns/src/lib.rs edited: netray-ip not tested | green | tests/repo/test_harness_quick_p2_c7.sh |
| C8 | S: only crates/dns/README.md edited: no crate selected; only test-repo (and reader scan) run | green | tests/repo/test_harness_quick_p2_c8.sh |
| C9 | S: clippy stub exits 1 on a dns change: first line harness-quick: refused: clippy, no cargo test, exit 1 | green | tests/repo/test_harness_quick_p2_c9.sh |
| C10 | S: green dns change: one ADLC-RAN line per non-main.rs file under crates/dns/tests/it/ and crates/web/tests/it/, none for crates/email/tests/it/ | green | tests/repo/test_harness_quick_p2_c10.sh |
| C11 | S: crates/web/islands/src/x.ts edited: test-repo, check-frontend-dist, test-frontend and a cargo test over netray-web and netray run; no adlc-verify | green | tests/repo/test_harness_quick_p2_c11.sh |

### Runs

| group | coder runs | green by | tokens | seconds |
|---|---|---|---|---|
| G1 | 3 + 2 | opus | 88184 | 614 |

Between the two coders the orchestrator corrected two tests (`d8dc2e00`): C2 created an untracked `crates/email/tests/it` file that is itself a delta path, C3 expected one clippy line per package against R9's one combined line; C1 gained the case of an unknown `crates/<dir>` beside a crate edit.

### Reader

`specs/features/quick-netray/reader.p2.md`: 0 BLOCKER, 1 AMENDMENT, 0 DEFERRED, 0 NIT.

- AMENDMENT (phase 2, applied): requirement 14 now names `python3` beside git, bash, just and cargo; the script reads `cargo metadata` with `python3 -I`.

### Behavioural verification

The real script in a throwaway clone, `just` and `cargo` as echo stubs (`cargo metadata` real), `ADLC-RAN` lines filtered:

```
$ just harness-quick <base>   # delta: crates/dns/src/lib.rs
harness-quick: test-repo selected: crates/dns/src/lib.rs
harness-quick: fmt selected: packages netray-dns, netray-web, netray
harness-quick: clippy selected: packages netray-dns, netray-web, netray
harness-quick: test selected: packages netray-dns, netray-web, netray
[just test-repo]
[cargo fmt --all -- --check]
[cargo clippy -p netray-dns -p netray-web -p netray --all-features -- -D warnings]
[cargo test -p netray-dns -p netray-web -p netray]
exit=0
$ just harness-quick <base>   # delta: crates/web/islands/src/x.ts
harness-quick: test-repo selected: crates/web/islands/src/x.ts
harness-quick: check-frontend-dist selected: crates/web/islands/src/x.ts
harness-quick: test-frontend selected: crates/web/islands/src/x.ts
harness-quick: fmt selected: packages netray-web, netray
harness-quick: clippy selected: packages netray-web, netray
harness-quick: test selected: packages netray-web, netray
[just test-repo]
[just check-frontend-dist]
[just test-frontend]
[cargo fmt --all -- --check]
[cargo clippy -p netray-web -p netray --all-features -- -D warnings]
[cargo test -p netray-web -p netray]
exit=0
```

## Phase 3 — Markdown reader scan

### Criteria

| id | criterion | status | test file |
|---|---|---|---|
| C1 | R11: for each doc path the needles are the path and its parent dir when that has at least two components; every crates/*/tests/**.rs containing a needle selects one target (tests/<stem>.rs as --test <stem>, tests/it/<module> as --test it <module>::, tests/it/common or main.rs as --test it), with required-features plus testing when declared; a target whose package is already selected under R8 is not run again | green | tests/repo/test_harness_quick_p3_c1.sh |
| C2 | S: specs/sdd/v2.md edited: cargo test -p netray-web --test it openapi_sdd:: and --test it api_dns_document:: run besides just test-repo | green | tests/repo/test_harness_quick_p3_c2.sh |
| C3 | S: specs/rules/workflow-rules.md edited, named by no test: only just test-repo runs | green | tests/repo/test_harness_quick_p3_c3.sh |
| C4 | S: root README.md edited: needle is README.md alone, no parent needle (.) scanned | green | tests/repo/test_harness_quick_p3_c4.sh |
| C5 | S: specs/sdd/v2.md and crates/web/src/lib.rs edited: netray-web tests run once in the closure run, no separate --test it openapi_sdd:: run | green | tests/repo/test_harness_quick_p3_c5.sh |
| C6 | S: only crates/email/README.md edited, parent named in crates/email/tests/it/contract_golden.rs: cargo test -p netray-email --test it --features testing contract_golden:: runs | green | tests/repo/test_harness_quick_p3_c6.sh |
| C7 | S: doc path named by a tests/<stem>.rs target with required-features testing: runs as cargo test -p <package> --test <stem> --features testing | green | tests/repo/test_harness_quick_p3_c7.sh |

### Runs

| group | coder runs | green by | tokens | seconds |
|---|---|---|---|---|
| G1 | 2 | sonnet | 41276 | 350 |

Two protected tests changed beside the code: `tests/repo/test_harness_quick_p2_c3.sh` (`70acaf0e`), whose islands README case now expects the reader-scan run of `stream_wire::` (R11: `crates/web/tests/it/stream_wire.rs` names `crates/web/islands`), and `tests/repo/test_harness_quick_p3_c1.sh` (`c75b45ee`), whose module filter regex now accepts `--features` before the filter, the order scenario C6 pins. The coder stopped after two runs on that contradiction; the orchestrator's run after the C1 fix is green.

Decision (agent, `quick-netray/triage-7`): a test-file hit that maps to no cargo test target exits 2 (could not check); R11 is silent on it.

### Reader

none: review reads this range

### Behavioural verification

The worktree's `scripts/harness-quick.sh` in a throwaway clone, `just` and `cargo` as echo stubs (`cargo metadata` real), `ADLC-RAN` lines filtered:

```
$ just harness-quick <base>   # delta: specs/sdd/v2.md
harness-quick: test-repo selected: specs/sdd/v2.md
harness-quick: test selected: reader scan crates/web/tests/it/api_dns_document.rs
harness-quick: test selected: reader scan crates/web/tests/it/openapi_sdd.rs
[just test-repo]
[cargo test -p netray-web --test it api_dns_document::]
[cargo test -p netray-web --test it openapi_sdd::]
exit=0
$ just harness-quick <base>   # delta: crates/email/README.md
harness-quick: test-repo selected: crates/email/README.md
harness-quick: test selected: reader scan crates/common/tests/fetch_guards.rs
harness-quick: test selected: reader scan crates/email/tests/contract_status.rs
harness-quick: test selected: reader scan crates/email/tests/it/contract_golden.rs
harness-quick: test selected: reader scan crates/web/tests/it/contract_beacon.rs
[just test-repo]
[cargo test -p netray-common --test fetch_guards --features fetch]
[cargo test -p netray-email --test contract_status --features testing]
[cargo test -p netray-email --test it --features testing contract_golden::]
[cargo test -p netray-web --test it contract_beacon::]
exit=0
$ just harness-quick <base>   # delta: specs/rules/workflow-rules.md
harness-quick: test-repo selected: specs/rules/workflow-rules.md
[just test-repo]
exit=0
```

### Checks to build

- A `tests/repo/*.sh` under `set -o pipefail` that pipes into `grep -q` (SIGPIPE flake, `tests/repo/test_spectrum_module.sh:105`): a repo check `tests/repo/test_no_pipefail_grep_q.sh`.
- A `tests/repo/*.sh` that writes to a literal `/tmp/` path instead of its `mktemp -d` (`tests/repo/test_harness_quick_p3_c1.sh:18`): a repo check `tests/repo/test_no_literal_tmp.sh`.
