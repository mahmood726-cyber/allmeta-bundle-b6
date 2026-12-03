# robma-reproducible

Validation archive for the allmeta `robma` web page ("Robust Bayesian Meta-Analysis", `robma/index.html` +
`shared/robma.js`): original commit 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1; corrected commit
4dc911779fe77388fb3d88c20269ae3b57da8047 on the local branch `f1000/p56-robma` (not pushed, not released).

## What the page computes (and what it does not)

Four models with prior probability 1/4 each - effect absent/present (mu = 0 or mu ~ N(0, 1)) x heterogeneity
absent/present (tau = 0 or tau ~ Half-Normal(0, 1)) - with their marginal likelihoods, posterior model probabilities,
inclusion Bayes factors for effect and heterogeneity, inclusion probabilities and the model-averaged effect. It is
deterministic (no MCMC, no bridge sampling). It does NOT fit publication-bias components (selection-model weight
functions, PET, PEESE): that part of RoBMA is offered only as a downloadable R script for the RoBMA package. The
validation therefore covers the effect x heterogeneity sub-ensemble; no selection-weight or PET-PEESE quantity exists
on the page to be checked (0 checks, not counted as passes).

## One command

    Rscript --no-environ R/validate.R              # rebuilds corpus and R reference, scores all captures, planted defects
    Rscript --no-environ R/validate.R --recapture  # also re-runs the amended-harness captures in Node.js (identical output required)
    Rscript --no-environ R/validate.R --metabma    # also re-runs the metaBMA cross-check (loads rstan, > 300 MB)

Exit status 0 = GATE PASS. Version checks fail closed (R 4.6.0, jsonlite 2.0.0, BayesTools 0.3.0, metaBMA 0.6.9,
metafor 5.2.1; RoBMA 4.0.0 for the R-script check). Packages are read from `../Rlib` or the folder in `P56_RLIB`.
Node.js 24 for captures. `Rscript R/make_tables.R` writes the descriptive failure attribution and run-time tables.

## Results (3 Nov 2026)

| | original page (72fe82d) | corrected page (4dc9117) |
|---|---|---|
| as pre-registered (harness + comparison of PREREG commit 654e93d) | 497/757 | 755/757 |
| with post hoc amendments A1-A3 | 608/757 | 757/757 |
| R-script API check (RoBMA 4.0.0) | fail (`RoBMA(y = y, se = se)`: "argument 2 matches multiple formal arguments") | pass |
| worked example (not gated) | 30/32 | 32/32 |

By tier, amended: original D 64/69, Q 194/267, display 229/286, spec 101/113, repeat 20/22; corrected 69/69, 267/267,
286/286, 113/113, 22/22. Oracle self-checks 178/178 (R closed form vs `integrate()`, nested 2-D integration,
substitution, BayesTools 0.3.0 prior densities, metaBMA 0.6.9 on the 12 synthetic datasets; metaBMA agrees on all 22
datasets, 88/88). Planted defects on the corrected capture: PD1, PD2, PD3, PD4b rejected; PD4 as pre-registered NOT
rejected (its 7.9e-10 change is below the 1e-9 floor; amendment A4). Stochastic tier (RoBMA 4.0.0 MCMC): NOT RUN -
JAGS is not installed on the compute machine (see "Limits").

Pre-registered vs amended: the pre-registered fixed count misses 2 D checks (E04, E08: H0FE likelihood exp(-1107.5) and
exp(-966.3) are 0 in double precision; A2 reads the new log-scale export). The pre-registered original count is lower
mainly because the vm-context harness ran the page 15-23x slower than plain V8 (A3), so 6 datasets hit the 120 s limit
instead of 2. The pre-registered comparison also listed 7 original-page display checks as ties although the shown
numbers were far from the reference (A1).

## Defects found in the original page (`results/failure_attribution.csv`, `results/rootcause/`)

| id | defect | evidence |
|---|---|---|
| F1 | Adaptive Simpson with an ABSOLUTE tolerance (1e-10 / 1e-9) applied to the unscaled likelihood exp(logLik): when the likelihood is large (k = 30 with typical SMD standard errors; integrand up to 3e9 for k = 100) the tolerance is below the rounding error, the recursion runs to its depth limit and the page computes for 19 s (S03), 92 s (S09) or more than 120 s (S12, E09) in plain V8 on every keystroke | `results/rootcause/evaluation_counts.jsonl` (2e7 evaluations without converging), `results/timing.csv` |
| F2 | The same absolute tolerance on a SMALL likelihood accepts coarse estimates, and the 5-point start of the tau integrals misses a narrow peak: e.g. E03 (30 studies, SE 0.05) log marginal of H0RE -57.27 vs -0.66, BF(heterogeneity) shown as "favours null" instead of "extreme"; E10 (tau = 1) P(effect) 0.549 vs 0.810 | `results/checks-original.csv` |
| F2b | Marginal likelihoods returned on the natural scale: below exp(-745) they are 0 (E08 shown as 0.000e+0, true 2.280e-420) | `results/checks-original.csv` |
| F3 | The exported quadrature routine returns 3.5e-194 for a normal density (mean 0.3, SD 0.01) on [-9, 9] (true 1) | D3 checks |
| F4 | The downloadable R script calls `RoBMA(y = y, se = se, seed = 1)`, which RoBMA 4.0.0 (current CRAN) rejects; it also uses RoBMA's default priors, not the page's | R-script API check |

Correction (`app/fix.patch`; failing test first: `tests/robma-engine.node.cjs`, 1/5 before, 5/5 after): all
quantities on the log scale; the mu integrals in closed form (normal-normal); the tau integrals located at their mode,
shifted so the peak is 1 and integrated on [0, mode] and [mode, 10]; the quadrature routine starts from 256 equal
panels; log marginal likelihoods and log BFs exported; the table formats marginal likelihoods from their logs; the R
script uses `RoBMA(yi = y, sei = se, measure = "SMD", prior_effect = ..., prior_heterogeneity = ...)` with the page's
priors. Corrected run time: at most 0.8 s per run in the vm harness and 43 ms in plain Node (E09, k = 100).

## Corpus, oracles, tolerances

See `PREREG.md`. 12 synthetic datasets with known truth (mu 0 / 0.3; publication bias none / selection; k = 5, 10,
30; tau = 0.1), 10 edge datasets (k = 2, identical estimates, precise studies, large effect, SE = 5, negative effects,
the page's built-in example, one SE = 0.005, k = 100, tau = 1), 2 refusal probes and a parse probe. Tolerances:
1e-9 relative to max(1, |R|) for closed-form components (log likelihood of H0FE, prior densities, the quadrature
routine on known integrals); 1e-6 for quadrature outputs (log scale for likelihoods and BFs); exact strings for the
display with a tie rule (A1). The tolerance 1e-6 is the accuracy the page itself states. Secondary (descriptive): Q
checks that also pass at 1e-9 - see `results/gate_counts.json` (`descriptive_Q_at_1e9`).

## Worked example

Lin et al. 2021, Critical Care 25:122 (CC BY 4.0, read on the PMC article page on 3 Nov 2026;
`corpus/LICENCE_EVIDENCE.md`): 9 trials of corticosteroids in ARDS, hospital mortality, log odds ratios. Corrected page
(identical to R to 1e-6): BF10(effect) = 10.00, P(effect) = 0.909; BF(heterogeneity) = 0.28, P(tau > 0) = 0.221;
model-averaged log OR -0.332 (OR 0.72). Values: `captured/worked_fixed.json`, `refs/worked_oracle.json`. These use
the page's N(0, 1) and Half-Normal(0, 1) priors on the log OR scale and no publication-bias component.

## Limits

- The stochastic comparison with the RoBMA package (PREREG section 6) and the descriptive full RoBMA-PSMA comparison
  were not run: RoBMA 4.0.0 needs JAGS, which is not installed on the compute machine. Nothing in this archive claims
  agreement with RoBMA's MCMC output.
- The page is a four-model sub-ensemble; it cannot detect or adjust for publication bias. On the selection-biased
  synthetic datasets its answers are those of a model without bias components.
- The harness drives the page's own scripts in Node.js with a simulated document (no browser rendering, no layout);
  `../hub/shared/a11y-landmarks.js` (UI only) is not loaded.
- The vm-context captures (`captured/*_prereg-harness.json`) are timing-dependent near the 120 s limit and are not
  re-run by `--recapture`.
- Very large Bayes factors are shown by the page's `toFixed(2)` as long digit strings (or JavaScript exponent notation
  above 1e21) and as "—" when they overflow; this display behaviour was left as is.
- The worked example's per-trial counts were transcribed from the article's Fig. 2 in an earlier lane; here only their
  totals were re-checked against the article text.

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration (commit 654e93d) and post hoc amendments A1-A4 |
| app/original, app/fixed, app/fix.patch | page snapshots (`SOURCE_SHA256`) and the diff |
| corpus/ | `build_corpus.R` output, worked example data and licence evidence |
| harness/ | page loader, capture scripts, root-cause probes |
| R/ | `build_corpus.R`, `build_worked_example.R`, `oracle.R`, `oracle_metabma.R`, `compare.R`, `validate.R`, `make_tables.R`, `common.R` |
| refs/ | R reference values |
| captured/ | page outputs (pre-registered harness and amended harness; run times in `*.timing.json`) |
| results/ | per-check tables, gate counts, self-checks, metaBMA cross-check, failure attribution, timing, root-cause probes |
| tests/ | the regression test added to allmeta and its output before / after the fix |
| expected/paper_values.json | numbers used in the paper, each with its source file |
| MANIFEST.sha256, verify_archive.py | inventory and its checker |
