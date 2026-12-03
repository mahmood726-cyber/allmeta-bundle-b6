# PREREG - validation of the allmeta `robma` web page (paper P56)

Written 3 Nov 2026, before any page output was compared with any reference. The page code was read (section 1) and the R
reference was being built when this file was written; no page result had been produced.

## 1. What the page computes (read from source, allmeta 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1)

`robma/index.html` + `shared/robma.js` (`AlmRoBMA.analysis`). Input: rows `label, yi, SE`; a row is kept when it has at
least three comma-separated fields, the last field parses to a finite SE > 0 and the second-to-last to a finite yi; at
least 2 kept rows are required ("Enter at least 2 studies.").

Ensemble: four models, prior probability 1/4 each:

| model | effect | heterogeneity | marginal likelihood |
|---|---|---|---|
| H0FE | mu = 0 | tau = 0 | prod N(y_i; 0, s_i^2) (closed form) |
| H1FE | mu ~ N(0, 1) | tau = 0 | adaptive Simpson over mu in muHat +/- (9 + abs(muHat)) |
| H0RE | mu = 0 | tau ~ Half-Normal(0, 1) | adaptive Simpson over tau in [0, 10] |
| H1RE | mu ~ N(0, 1) | tau ~ Half-Normal(0, 1) | nested adaptive Simpson (tau outer, mu inner) |

Outputs: the four marginal likelihoods, posterior model probabilities, inclusion Bayes factors BF10(effect) =
(H1FE + H1RE)/(H0FE + H0RE) and BF(heterogeneity) = (H0RE + H1RE)/(H0FE + H1FE) (prior-weighted), inclusion probabilities,
and the model-averaged effect muMA = P(H1FE) E[mu | H1FE] + P(H1RE) E[mu | H1RE]. The integrals use absolute tolerances
(1e-10 outer, 1e-9 inner) on the unscaled likelihood, which is evaluated as `exp(logLik)`.

NOT computed by the page (stated by the page itself): publication-bias components (selection-model weight functions,
PET, PEESE), MCMC, bridge sampling. The page offers a download of an R script for the RoBMA package for those. Therefore
the planned "selection-weight function" deterministic component has no page counterpart: it is reported as absent
(0 checks), never as a pass.

## 2. Corpus (`R/build_corpus.R` -> `corpus/corpus.json`; values rounded to 4 decimals)

- 12 synthetic datasets with known truth: mu in {0, 0.3} x publication bias in {none, selection} x k in {5, 10, 30};
  tau = 0.1; per-arm n uniform on 20..150; SE = sqrt(2/n); theta_i ~ N(mu, tau^2); y_i ~ N(theta_i, SE^2); selection: a
  study is kept when y/SE > 1.96, otherwise with probability 0.2, until k are kept. Seeds 56001-56012 (Mersenne-Twister,
  Inversion, Rejection).
- 10 edge datasets: E01 k = 2; E02 identical estimates; E03 30 precise studies (SE 0.05); E04 large effect with small SE;
  E05 SE = 5; E06 sign-flipped S11; E07 the page's built-in example; E08 one study with SE 0.005; E09 k = 100 with typical
  SMD standard errors; E10 true tau = 1.
- 3 probes: R01 one study and R02 empty input (refusal message, no result); P01 a parse probe (comment, blank, SE = 0,
  negative SE, non-numeric, two-field and padded rows; the rule in section 1 keeps 3 rows).

## 3. References

3.1 Deterministic R oracle (`R/oracle.R`, R 4.6.0), same priors as the page, all on the log scale: H0FE closed form;
H1FE closed form (normal-normal); H0RE and H1RE one-dimensional `integrate()` over tau in [0, Inf) (H1RE with the mu
integral in closed form), split at the mode, shifted by the maximum, rel.tol 1e-12; posterior probabilities and BFs by
log-sum-exp; E[mu | H1RE] by the ratio of two such integrals (positive and negative parts).

3.2 Prior densities: BayesTools 0.3.0 (RoBMA's prior package) `pdf(prior("normal", list(0, 1)))` and the same prior
truncated to [0, Inf), on a grid.

3.3 Oracle self-checks (app-independent, gated): H1FE closed form vs `integrate()` over mu (1e-9); H0RE vs the substitution
tau = u/(1 - u) (1e-9); H1RE vs nested two-dimensional `integrate()` (1e-8, two nested numerical integrals); posterior
probabilities sum to 1 (1e-12); BayesTools densities vs `dnorm` (1e-12); log marginal likelihoods vs metaBMA 0.6.9
`meta_bma(logml = "integrate")` with the same priors (1e-6 relative to max(1, |logml|), metaBMA's integrate() tolerance),
gated on the 12 synthetic datasets only, because metaBMA's documentation states that its numerical integration is not
robust for extreme data; the edge-case comparison is reported descriptively.

3.4 Stochastic comparator: RoBMA 4.0.0 (needs JAGS; see section 6).

## 4. Tolerances (fixed now; never tuned after results)

All comparisons |app - R| <= tol x max(1, |R|).

| tier | quantity | scale | tol | justification |
|---|---|---|---|---|
| D (deterministic, closed form) | log marginal likelihood of H0FE (likelihood of one model at fixed parameters); prior densities (D1); the page's exported quadrature routine on 5 integrals with known values (D3) | log for the likelihood | 1e-9 | no approximation involved (D3: smooth integrands at the routine's own default tolerance) |
| Q (page quadrature outputs) | log marginal likelihoods H1FE, H0RE, H1RE; log BF10(effect); log BF(heterogeneity); 4 posterior model probabilities; 2 inclusion probabilities; muMA | log for likelihoods and BFs, natural for probabilities and muMA | 1e-6 | adaptive quadrature is iterative; 1e-6 is the accuracy the page itself claims ("verified vs R integrate() to ~1e-6") |
| display | the 5 headline numbers and the 8 table cells, as strings | as shown (toFixed / toExponential(3)) | exact string | a reference value within its Q tolerance band of a rounding boundary is listed as a tie and not failed |
| spec | BF wording (page's own thresholds 1/3/10/100), k reported, R-script data equal the input, refusal and parse probes | exact | - | page's own documented rules |
| repeat | 3 runs of each item (separate processes) produce identical output | exact | - | the page claims a deterministic computation |
| S (stochastic, section 6) | see section 6 | | | |

Secondary, descriptive only (not gated): the number of Q checks that would also pass at 1e-9.

Each run has a 120 s limit (Node.js 24, separate process per run); a run that does not finish fails every check of
that item.

## 5. Gate

- Original page (72fe82d) and, if defects are found, the corrected page (local branch `f1000/p56-robma`): count
  passed/total separately for tiers D, Q, display, spec, repeat; plus the oracle self-checks. A result is only a pass at
  N/N.
- One R-script API check: the script produced by the page's download button is evaluated (without its
  `install.packages` line) with RoBMA 4.0.0 with `only_priors = TRUE` added to the generated call, so that only argument
  checking runs. Pass if no error.
- Planted defects (each must make the gate fail on the corrected capture, i.e. add failures):
  PD1 one dataset's H0FE marginal likelihood multiplied by exp(10 x 1e-9 x max(1, |log R|)) (10x the D tolerance);
  PD2 one dataset's posterior probability of H1RE + 1e-5 (10x the Q tolerance);
  PD3 one configuration (dataset) dropped from the capture;
  PD4 the page's normal density at one D1 grid point x (1 + 1e-8);
  PD5 (stochastic tier, if run) one dataset's BF10(effect) shifted on the log scale by 10x its stochastic bound.

## 6. Stochastic tier (RoBMA 4.0.0 + JAGS)

RoBMA 4.0.0 fits model ensembles by product-space MCMC (`BMA()` without publication bias) and single models by
`brma()`; per-model marginal likelihoods by bridge sampling (`add_marglik()`). Configuration: `measure = "SMD"`,
`prior_effect = prior("normal", list(0, 1))`, `prior_heterogeneity = prior("normal", list(0, 1), truncation = list(0, Inf))`
(the page's priors; checked with `only_priors = TRUE`: passed through unchanged, null components spikes at 0, prior
weight 1/2 per component -> 1/4 per model), default sampling (3 chains, 5000 saved, 2000 burn-in, 500 adapt).

- From `BMA()`: P(effect), P(heterogeneity), log BF10(effect), log BF(heterogeneity), the 4 posterior model
  probabilities, model-averaged mu.
- From `brma()` + `add_marglik()`: log marginal likelihood of H1FE, H0RE, H1RE.
- n = 10 runs per dataset with seeds 1..10, on all 22 datasets (not on the probes).
- The page is deterministic: its repeated-run SD is 0 (checked by tier "repeat"). Rule for each quantity: with m and s the
  mean and SD of the 10 RoBMA runs, pass if |page - m| <= t(9; 0.99865) x s / sqrt(10) + 1e-6 (two-sided 3-sigma
  coverage with the t distribution for n = 10; 1e-6 floor for quantities without Monte Carlo variation). Expected false
  failures: about 0.27% of checks.
- Resolution rule: if in any run a component (effect or heterogeneity) has inclusion probability exactly 0 or 1, or a
  model has posterior probability exactly 0 (never visited), the checks for that component's log BF and probabilities
  (or that model's probability) are replaced by: the page's value of min(p, 1 - p) (or the model probability) is
  <= 10/15000 (consistent with no visits in 15,000 draws).
- The same rule applied to the deterministic R oracle (in place of the page) is reported as a comparator check: a
  failure in both page and oracle is attributed to the comparator, and reported as such (the page count is still
  reported as is).
- Runs that fail RoBMA's convergence checks are kept and flagged.
- Descriptive, not gated: the full RoBMA-PSMA ensemble (`RoBMA()`, `model_type = "PSMA"`, the page's effect and
  heterogeneity priors, RoBMA's default bias priors), seed 1, on the 12 synthetic datasets: P(effect), BF10(effect),
  P(bias), model-averaged mu, against the page's values.

JAGS status when this was written: not installed on the compute machine. If JAGS is not installed, section 6 is not
run and is reported as not run (never as a pass).

## 7. Worked example

Only a dataset whose CC BY (or equivalent open) licence has been read on its licence page; otherwise none.

## Amendments

All four amendments are POST HOC: they were written on 3 Nov 2026 after the original page had been scored with the
pre-registered harness and comparison (497 of 757 checks). Both the pre-registered and the amended results are
reported (`captured/*_prereg-harness.json` scored with `compare(amend = FALSE)`; `captured/*.json` scored with
`compare(amend = TRUE)`).

A1 (post hoc; comparison code). The pre-registered tie rule for display checks (section 4: "a reference value within
its Q tolerance band of a rounding boundary is listed as a tie") was coded as "the band reaches a rounding boundary".
For a Bayes factor the band is BF x 1e-6 x max(1, |log BF|), which for BF above about 500 is wider than the 0.005
rounding step, so every such check became a tie and passed whatever the page showed (7 checks on the original page,
e.g. a shown BF of 1170512300.06 against a reference of 5652.84). Corrected rule: the pre-registered condition AND the
shown value itself lies within the reference's tolerance band, widened by half a unit of the last shown digit (for the
toExponential cells: on the log scale, band + 5e-4; for the BF wording: the shown word is the word of one end of the
band). The error was in the flattering direction; the pre-registered count is kept as recorded.
History of A1, stated because it was revised after a result: the first corrected rule (shown string must equal the
reference rounded at one end of its band) was written after scoring the original page; applied to the fixed page it
failed 5 display checks of Bayes factors between 4e11 and 9e81 whose shown and reference values differ by less than
1e-12 relative (e.g. 615073284956.55 vs 615073284956.60), i.e. far inside the pre-registered 1e-6 tolerance. It was
replaced by the rule above, which keeps the pre-registered condition and adds only the closeness requirement. The
fixed-page count under the first rule (752/757) is also reported.

A2 (post hoc; comparison). The natural-scale values cannot represent some reference values (E08: H0FE marginal
likelihood = exp(-966.26), which is 0 in double precision). When the page exports log-scale values (`logMarginal`,
`logBfEffect`, `logBfHetero`; added by the fix), the D and Q checks of those quantities use them. Without the export,
the natural-scale value is used as before.

A3 (post hoc; harness). The pre-registered harness ran the page's scripts in a separate Node vm context. Measured on
the original page afterwards: the same analysis took 198 ms in plain Node and 3,090-4,594 ms in a vm context (S01), and
S03 took 19.2 s in plain Node, so the 120 s limit was hit because of the harness, not only because of the page (a
browser runs this code at plain-V8 speed). Amended harness: the same simulated document is installed as globals of the
(one-per-run) Node process and the scripts run in its main context; everything else (input text, events, 3 runs,
120 s limit) is unchanged. The vm-context captures are timing-dependent near the limit and are kept as recorded; only
the A3 captures are re-run by `validate.R --recapture`.

A4 (post hoc; planted defect). PD4 as pre-registered (normal density at x = -1.8 multiplied by 1 + 1e-8) changes the
value by 7.9e-10, below the 1e-9 floor of the D tolerance (relative to max(1, |R|), i.e. absolute for densities < 1),
so it was NOT rejected. That result is reported; PD4b applies the same perturbation at the grid point with the largest
density (x = 0; change 4.0e-9) and is the gated version.
