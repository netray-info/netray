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
