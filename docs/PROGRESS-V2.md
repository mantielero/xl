# PLAN-V2 progress

One checkbox per phase/block. Record the last `t1`/`t2` result (date + commit)
after each gate.

## Phases

- [x] **Phase 0 — preparation** (see notes below)
- [~] Phase 1 — shared `core` types: extracted to `src/xl/core/{style,errors,refs}.nim`;
      dependents import `core`, not `legacy`. Oracle move deferred to phases 3+5
      (see DECISIONS).
- [~] Phase 2 — editor engine (`book/`): **2a done** — sparse cell model
      (`book/model`), shared-string interning (`book/sst`) and the deduplicating
      style table (`book/styletable`), with `tests/unit/tbookmodel.nim`. Next:
      2b sheet XML load/serialize with raw spans + dirty tracking; 2c byte
      identity and locality tests over the corpus.
- [ ] Phase 3 — ergonomic facade
- [ ] Phase 4 — functional parity (blocks 1–7)
- [ ] Phase 5 — migrate tests, examples, CLI and docs
- [ ] Phase 6 — delete `legacy`
- [ ] Phase 7 — rebuild CI

## Phase 0 checklist

- [x] Tag `v1-legacy-final` on the last legacy commit.
- [x] Disable CI (`.github/workflows/test.yml` → `workflow_dispatch` only).
- [x] Local test infra: `nimble t0|t1|t2|tsan`, `tools/check-deps.sh`,
      `tools/ratchet.sh`, `.githooks/pre-push` (install with
      `git config core.hooksPath .githooks`).
- [x] Baseline `.ratchet` (56 files, 2044 `doAssert`).
- [ ] Move `legacy.nim` + `private/xn.nim` out of `src/` — **deferred to phase 1**
      (see `DECISIONS.md`: moving them now breaks `styles/typemap/richtext/
      writer`, which still need their types until phase 1 extracts `core`).
- [ ] Capture legacy goldens (`tests/golden/`).
- [x] `docs/API-V2.md` (frozen target API).
- [ ] `tests/contract/tapi_sketch.nim` compiling (kept out of `t1` until phase 3).

## Gate log

| Date | Commit | t0 | t1 | t2 | Notes |
|------|--------|----|----|----|-------|
| 2026-12-03 | phase 0 | ok | ok | – | goldens basic/edit generated; legacy move deferred to phase 1 |
| 2026-12-03 | phase 1 | ok | ok | – | core/{style,errors,refs} extracted; 1 dependency exception left (src/xl.nim) |
| 2026-12-03 | phase 2a | ok | ok | – | book/{model,sst,styletable} + tbookmodel; no src/ import of book yet |
