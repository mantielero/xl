# Baseline for the evolution plan

The baseline is the commit that this repository was forked from:

- **Commit:** `3f4a3ee50eff48e03502a6d3a5dc335ff9ba00b6`
- **Date:** 2024-07-13T02:33:11+08:00
- **Subject:** `Merge pull request #6 from igordsm/date-1900`
- **Upstream project:** `khchen/xl` (the local fork is `mantielero/xl`)

## Source layout discrepancy

`AGENTS.md` expects a read-only copy at `upstream/xl/`. This repository does not
have that copy. The fork itself is the baseline: the original sources remain in
Git history at the commit above. They can be inspected without modifying the
working tree, for example:

```bash
git show 3f4a3ee50eff48e03502a6d3a5dc335ff9ba00b6:xl.nim
```

The baseline tree contains the library at the repository root (`xl.nim`,
`xl/private/xn.nim`, `xl.nimble`), the examples in `examples/` and the date test
in `tests/dates/`. No `src/` tree exists at that commit; the evolved library
keeps the root-level public module for compatibility and will move code behind
re-exports gradually.

## Changes relative to the baseline

The only change to the baseline library sources is a one-line bug fix in
`nextId()` (`xl.nim`): increment the relationship id counter when `rIdN` is
already used. Without it, a workbook with non-contiguous relationship ids loops
forever. This fix does not change the public API and is recorded in
`changelog.md`.

All other Phase 0 work adds tests, fixtures, benchmarks, documentation and CI;
it does not alter the frozen public API. `tests/contract/tgolden.nim` pins that
API with executable save/load assertions derived from the baseline examples and
the baseline date test.
