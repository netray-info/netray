---
class: guard-misclassifies-lookalike-input
repeat-of: none
---
# A Markdown fixture inside a crate was routed as documentation

**What failed.** `scripts/harness-quick.sh` matched `*.md` before `crates/*/*`, so `crates/web/tests/fixtures/v1-site/og/NOTES.md` selected `test-repo` alone. `crates/web/tests/it/guide_og.rs:28` reads that directory through `CARGO_MANIFEST_DIR`, a path the repo-relative reader-scan needles never match, and `guide_og.rs:60` asserts the exact listing: the recipe exited 0 on a delta the full contract refuses (review F1, `e91eb6ae..83ed64b6`).
**What worked.** Route by location before extension: a `*.md` under `crates/<dir>/<sub>/` also selects the crate closure, crate-root Markdown stays doc-only (`15e0bbdd`, `tests/repo/test_harness_quick_review_f1.sh`).
**How to notice next time.** A routing rule keyed on a file's extension sends a file to a cheaper path although a test reads it by a manifest-relative path.
