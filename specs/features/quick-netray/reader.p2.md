### Reader

```
COUNTS blockers=0 majors=0 minors=0
COUNTS amendments=1 deferred=0 nits=0
LENSES Engineering, Testing
AMENDMENT | specs/features/quick-netray/spec.md:53 | Requirement 14 says the repo check needs only git, bash, just and cargo, but Phase 2 makes the script (and so every test that drives it) need python3 to read cargo metadata; when python3 is missing the recipe exits 2 and blames cargo ("could not check: cargo metadata unreadable") | a runner whose PATH has git, bash, just and cargo but no python3, with a delta that edits crates/dns/src/lib.rs: scripts/harness-quick.sh:49 fails with status 127 and the script exits 2 with the cargo message; today it causes no wrong result, because both named runners and 10 other tests/repo checks already use python3 | affected_phase: 2 | repaired_in_phase: no
```

```quote specs/features/quick-netray/spec.md:53
14. `tests/repo/test_harness_quick.sh` drives the recipe in a throwaway clone with stubs for `cargo` (passing `metadata` to the real cargo) and `just` (every recipe the script calls) on `PATH` that log their arguments and exit with a code the test sets. The check runs wherever `test-repo` runs, locally, in GitHub CI (`.github/workflows/ci.yml:57`, `just check`) and in the Gitea gate (`.gitea/workflows/adlc-gate.yml:75`): it needs only `git`, `bash`, `just` and `cargo`, writes only under its `mktemp -d`, and commits in the clone with its own identity and signing off (`GIT_CONFIG_COUNT`, as `tests/repo/test_release_guard.sh` does) (agent default, confirmed by operator, 2026-12-08).
```

```quote scripts/harness-quick.sh:49
    pkg_table=$(printf '%s' "$meta" | python3 -I -c '
```

What was traced and found sound on this phase's own path:

- Crate closure. Real `cargo metadata --no-deps` edges, over normal, dev and build kinds, gave these selections. dns gave netray-dns, netray-web, netray. ip gave netray-ip, netray-web, netray. netray alone gave netray. Deleted crates, non-package `crates/<dir>` and files directly under `crates/` all route to `adlc-verify` as unknown paths. A path with spaces stays one path.
- Cargo checks. The narrowed `cargo clippy -p … --all-features -- -D warnings` was run in a temp target dir for the web, store, dns, common and model closures. All are clean on the current tree. `cargo test -p netray-dns -p netray-web -p netray --no-run` builds netray-dns's `it` target and its `required-features = ["testing"]` targets, so dev-dependency feature unification holds. netray-ip runs only through the two `test-rust-offline` lines. A failing test run stops before any `ADLC-RAN` line.
- Cross-crate file reads in Rust tests. Every read of `include_str!`/`CARGO_MANIFEST_DIR` outside its own crate lands in a crate the reader depends on, or under a global input (`tests/fixtures/`, `tests/acceptance/fixtures/`). The one exception is `specs/sdd/v2.md`, which is Phase 3.
- Islands and frontend selection. islands tests and tsconfig read only files under `crates/web/islands`. The npm workspaces hold only islands. A mixed islands and dns delta runs test-repo, check-frontend-dist, test-frontend, fmt, clippy and test in the order of requirement 12.
- ADLC-RAN lines. These come from `git ls-files --cached --others --exclude-standard` per selected package directory, without `main.rs`, the same set `test-rust-offline` prints for those directories.
- Exit codes and output. The refused line comes first, then the selection lines and the buffered output, and the exit is 1. `could_not_check` exits 2. All 12 harness-quick repo checks (Phase 1 and p2 C1 to C11) pass.
