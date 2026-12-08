## Phase 3 — Markdown reader scan

## Groups
G1: C1, C2, C3, C4, C5, C6, C7. All seven criteria change one production file, `scripts/harness-quick.sh`. One protected Phase 2 test has to follow R11 (step 6).

## Plan
### G1
1. `scripts/harness-quick.sh` — change — needles and the scan (C1, C3, C4). Add a `# ---- reader scan` section after the closure block. It runs only when there is no global and no unknown path and `doc_paths` is non-empty. A global or unknown path goes to `adlc-verify`, and no scan runs.
   - **Needles.** For each doc path `p`, add `-e "$p"` to a `needles` array. Add `-e "${p%/*}"` too when `p` contains `/` and its parent `${p%/*}` also contains `/`. This gives `specs/sdd` but not `specs`, `docs` or `.` (C3, C4). Deleted paths and both sides of a rename are in `doc_paths` already, and they stay needles.
   - **Hits.** Turn on `nullglob` locally for `dirs=(crates/*/tests)`, then run `grep -rlF --include='*.rs' "${needles[@]}" -- "${dirs[@]}"` piped through `LC_ALL=C sort`.
     - `--include` must come before the operands: BSD grep (macOS `/usr/bin/grep`) treats an option after a path as a file.
     - Exit 1 means no hit. Exit 2 or higher means `could_not_check "reader scan failed"`.
   - **Phase 1 stays cargo-free.** With no hit, the scan neither calls `cargo metadata` nor selects anything, so these Phase 1 cases keep an empty cargo log: C16 `CONTRIBUTING.md`, C18 `specs/rules/*`, C17 `docs/ip-enrichment.md`, and Phase 3 C3 `specs/rules/workflow-rules.md`.
   - Fix the `doc_paths` comment at :66 ("unused until then").
   — hangs on `doc_paths`, scripts/harness-quick.sh:66 and :88-92, and the closure guard, scripts/harness-quick.sh:128/:139.
2. `scripts/harness-quick.sh` — change — map hits to targets (C1, C2, C6, C7). Do this only when there are hits.
   - Call `load_workspace`. It is the only cargo call, and the stub passes `metadata` through unlogged.
   - Then run `printf '%s' "$meta" | python3 -I -c '…' <hits…>`. Use a pipe, not a here-string: Phase 1 C22 has an empty `TMPDIR`.
   - For each hit, python finds the package whose manifest dir `d` (relpath, as in `load_workspace`) satisfies `hit` startswith `d + "/tests/"`. With `rel` = the rest of the path:
     - `rel` has no `/`: the test target whose relpath `src_path` == hit, filter empty.
     - `rel` starts with `it/`: the target whose `src_path` == `d/tests/it/main.rs` (name `it`).
       - Filter empty when the second component is `main.rs` or `common`.
       - Otherwise the filter is the second component, minus `.rs`, plus `::`. That covers `p3c1mod.rs` → `p3c1mod::` and `p3c1dir/inner.rs` → `p3c1dir::`.
   - Features are the target's `required-features` (the key is absent when unset), then `testing` if `"testing" in package["features"]`, de-duplicated in that order and joined by `,`.
   - Print `pkg<TAB>target<TAB>features<TAB>filter<TAB>hit` per hit.
   - **Spec gap: decide and record in `report.md`'s decision notes.** A hit that maps to no target is not covered by R11. Examples are `crates/netray/tests/support/mod.rs`, a non-autotest `tests/<stem>.rs`, or a non-workspace `crates/<d>`. The plan fails closed: python exits non-zero and the script calls `could_not_check "reader scan: <hit> maps to no test target"`. No tree path hits this today for any Phase 1–3 test delta.
   - Read the lines with a `while IFS=$'\t' read` loop. Skip a line whose `pkg` is in `pkgs` (R8 closure: C5 drops `openapi_sdd::`/`api_dns_document::` when netray-web is in the closure).
   - Build the argument string `-p <pkg> --test <target>`, then `--features <f>` when `f` is set, then `<filter>` when set. That yields `-p netray-email --test it --features testing contract_golden::` (C6), `-p netray-email --test contract_status --features testing` (C7), `-p netray-web --test it openapi_sdd::` (C2; netray-web declares no `testing`) and `-p netray-dns --test readme_probe --features testing` (C4).
   - De-duplicate identical argument strings in first-seen order, and append the hit to that entry's reason. The results go in the parallel arrays `scan_args` and `scan_reasons` (bash 3.2: no nested arrays).
   - C4 counts one `cargo test` line per README.md-naming file. Only the planted `readme_probe.rs` names it, so de-duplication cannot drop below that count.
   — hangs on `load_workspace`, scripts/harness-quick.sh:46-57, and `pkgs`, scripts/harness-quick.sh:126-169.
3. `scripts/harness-quick.sh` — change — selection (R12 order). `select_check` gets an optional third argument, the run id, defaulting to `$1`. It appends the id to `selected` and prints `harness-quick: $1 selected: $2`.
   - In the `else` branch, after the `fmt clippy test` loop, call `select_check test "reader scan ${scan_reasons[$i]}" "test:$i"` for each index.
   - A doc-only delta with hits thus selects `test-repo` and then one `test` per target, with no fmt or clippy (C6 negative). `test-repo` stays selected through `reason_test_repo` (C2, C3).
   — hangs on `select_check`, scripts/harness-quick.sh:174-177, and the selection branch, scripts/harness-quick.sh:183-195.
4. `scripts/harness-quick.sh` — change — run the scan targets.
   - In `run_check`, add `test:*)`. It reads `${scan_args[${1#test:}]}` into a local array with `read -ra` and runs `cargo test "${arr[@]}" 2>&1`.
   - Scan targets print no `ADLC-RAN` lines: R9 covers the closure only.
   - In the run loop, the refused line prints `${check%%:*}`, so a failed scan target reads `harness-quick: refused: test` (R12).
   — hangs on `run_check`, scripts/harness-quick.sh:226-240, and the run loop, scripts/harness-quick.sh:242-253 (refused line :248).
5. Header comment, scripts/harness-quick.sh:1-3 — no change unless it names phases. It does not today. — hangs on nothing to change.
6. `tests/repo/test_harness_quick_p2_c3.sh` — change (protected test; needs `ADLC-Test-Change: tests/repo/test_harness_quick_p2_c3.sh -- R11 reader scan: needle crates/web/islands is named by crates/web/tests/it/stream_wire.rs:2`).
   - **Conflict.** The islands-README neighbour at :49 asserts an empty cargo log. Under R11, `crates/web/islands/README.md` has the needle `crates/web/islands`, and `crates/web/tests/it/stream_wire.rs:2` contains it. So the scan correctly runs `cargo test -p netray-web --test it stream_wire::`, and the test turns red once G1 lands.
   - **Change.** Replace :49 with two assertions:
     - the cargo log is exactly `cargo test -p netray-web --test it stream_wire::`;
     - no `cargo fmt`/`cargo clippy` and no closure `cargo test -p netray-web -p netray`.

     This keeps the "Markdown rule, not R10" intent.
   - **Caller decision.** Tamper may classify this as `assertions lowered`, which needs operator approval. The alternative is a spec change exempting `crates/web/islands`, which R11 does not support.
   — hangs on the neighbour case, tests/repo/test_harness_quick_p2_c3.sh:41-49.
7. Verification, no production file:
   - `git add` the script and the test. `hq_setup` clones HEAD and copies only `justfile` and `scripts/`, so a test change has to be committed before its run counts.
   - Run `bash tests/repo/test_harness_quick_p3_c<N>.sh` for N=1..7, `bash tests/repo/test_harness_quick_p2_c<N>.sh` for N=1..11, and `bash tests/repo/test_harness_quick.sh`. Phase 1 C7's `specs/sdd/v2.md` and `tests/acceptance/notes.md` rows now produce scan lines, but they check only the just log. C22's nested run calls `cargo metadata` with an empty `HOME` and `TMPDIR`, which must stay empty: no here-strings, `python3 -I`.
   - Run `just adlc-verify` and read the `verified:`/`refuted:` line.
