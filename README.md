# Bayesian meta-analysis tools in the browser: few-study priors, model averaging, MAP priors, elicitation, reverse-Bayes: validation archive

Bundle B6 of the allmeta paper series (restructure plan of 2 Dec 2026). It collects the per-paper validation archives for the Bayesian meta-analysis tools: each archive checks a browser page against an R reference (ReplicationSuccess, SHELF, RBesT, bayesmeta, an R model-averaging reference) under a pre-registered protocol and holds the inputs, reference values, results and its own verifier.

This repository holds the validation archive of each paper in the bundle. Each folder under `tools/` is
the exact file tree of that paper's own archive at the pinned commit (exported with `git archive`, so every file has
the committed bytes). There is one later edit. On 28 December 2026 personal folder paths were removed from some of these files, and the hash lists were updated. No input, reference value, result or count changed. The field `edited_after_import` in `SOURCES.json` lists the files. Where each archive came from, its commit, git tree
and file count, its own verifier command and the result of running it are in `SOURCES.json`. Papers listed for the
bundle but not included are in `EXCLUDED.md`, with the reason.

## Contents

| Paper | Tool | Folder | Pinned commit | Per-tool DOI | Status |
|---|---|---|---|---|---|
| P26 | allmeta reverse-bayes page (ReplicationSuccess) | `tools/P26-reverse-bayes-reproducible/` | `14175776f260` | none | public, not released |
| P32 | PriorLab page (repo priorlab) vs SHELF | `tools/P32-priorlab-reproducible/` | `78405d49ea09` | none | public, not released |
| P36 | allmeta mapriors page (RBesT) | `tools/P36-mapriors-reproducible/` | `887da3d72118` | none | public, not released; placeholders unfilled |
| P47 | allmeta bayesian-ma, bma-tau-priors, bayesian-mcmc pages (bayesmeta) | `tools/P47-bayes-ma-reproducible/` | `9daff814438d` | none | not public; placeholders unfilled |
| P56 | allmeta robma page (R reference) | `tools/P56-robma-reproducible/` | `fc171457cd8d` | none | not public; placeholders unfilled |

## How to verify

1. `python verify_bundle.py` (Python 3, standard library only). It re-hashes every file against `MANIFEST.sha256`,
   reports missing or extra files, and checks the file count of every `tools/` folder against `SOURCES.json`.
   It prints `BUNDLE PASS` and exits 0, or lists each problem and exits 1.
2. Each tool's own checks: run the command recorded under `verifier` in `SOURCES.json` from inside that tool's
   folder (some need R, Node.js or Python packages; see the tool's own README).
3. To compare with the source repository (for folders without `edited_after_import`): the file tree of `tools/<folder>/` equals `git archive <commit>` of the
   recorded commit, and its git tree hash is recorded in `SOURCES.json`.

## Licence

The bundle tooling (top-level files) is MIT, see `LICENSE`. Each `tools/` folder keeps its own licence; all five carry an MIT LICENSE file. Third-party material inside the folders keeps the licence stated there.

## Files at the top level

`README.md`, `SOURCES.json`, `EXCLUDED.md`, `MANIFEST.sha256` (SHA-256 of every file except itself),
`verify_bundle.py`, `.zenodo.json`, `LICENSE`, `.gitattributes` (`* -text`, so no line endings are converted).
