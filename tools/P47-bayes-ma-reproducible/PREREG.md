# PREREG - P47: Bayesian random-effects meta-analysis for few studies (three allmeta web pages vs bayesmeta)

Written 3 Nov 2026, committed before any app-vs-R comparison. Amendments, if any, are appended at the end as
A1, A2, ...; each says whether it was made before or after a result (post hoc), and post hoc amendments report both
the pre-registered and the amended counts.

## 1. What is validated

Source: GitHub `mahmood726-cyber/allmeta`, commit `72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1` (main, 30 Oct 2026).
Three web pages, treated as one paper:

| page | engine | model |
|---|---|---|
| `bayesian-ma/` | inline script + `shared/ma-core.js` (Paule-Mandel) | conjugate normal prior mu ~ N(mu0, tau0^2), tau2 plugged in (0, Paule-Mandel, or manual); posterior of mu given tau2, 95% CrI, P(mu < c), P(-d < mu < d) |
| `bayesian-mcmc/` | inline script (Gibbs for theta_i and mu, Metropolis for tau) | mu ~ N(0, 1000^2), tau ~ half-normal(scale); posterior mean/SD/95% CrI of mu, mean/95% CrI of tau, 95% posterior predictive interval for a new study effect |
| `bma-tau-priors/` | `shared/bma-tau.js` | flat prior on mu; six tau priors (half-normal 0.5 and 1, half-Cauchy 0.5 and 1, inverse-gamma(0.1, 0.1) on tau^2, uniform(0, 5) on tau); per-prior posterior mean/SD of mu, posterior mode of tau^2, marginal-likelihood weights; model-averaged mean, SD and 95% CrI of mu |

The pages are run in Node.js (24.x) by `harness/page.cjs`, which loads each page's own scripts in the page's order in a
vm context with a minimal document; the harness types the inputs into the page's own text area and fields and fires the
page's own input event / Run button. UI-only scripts not loaded: `shared/toast.js`, `hub/shared/a11y-landmarks.js`,
`hub/shared/results-export.js`, `hub/shared/chart-export-auto.js`. For `bayesian-ma` the pure-compute hook
`window.__almBayesMA` that the page defines (same functions as the page) is also read, because the page itself exposes
only mu and the CrI at full precision. For `bayesian-mcmc` the page seeds its chains from the clock (`Date.now()`); the
harness pins `Date.now()` per replicate (section 5) and records `window.__almLastMCMC()` after the page's own Run.

## 2. Comparator

R 4.6.0, **bayesmeta 3.5** (Roever 2020, J Stat Softw 93(6)), metafor 5.2.1, jsonlite 2.0.0; versions asserted by
`R/common.R` (validate.R stops with status 3 on any mismatch).

bayesmeta computes the marginal posterior of tau exactly (density, distribution function and quantiles via numerical
integration and root finding) and the conditional moments of mu given tau in closed form (`cond.moment`); its marginal
posterior of mu is a DIRECT-algorithm discrete mixture whose accuracy is controlled by `delta`/`epsilon` (defaults
0.01 / 1e-4). Calibration of the oracle only (3 Nov 2026, before this document; no app output was run or compared): over
this corpus the default DIRECT mixture differs from adaptive quadrature by a median 5e-5 (relative to max(1, |R|)),
up to 3.5e-3 for quantiles and 1.3e-2 for SDs, and by 0.18 for the SD of mu under inverse-gamma(0.1, 0.1) with k = 3,
where the integrand decays like tau^-1.2 and the DIRECT support is truncated; tightened settings
(`delta = 1e-5, epsilon = 1e-7`) were too slow (> 10 min per object) and failed ("integral probably divergent") on
heavy-tailed priors. The DIRECT mixture is therefore not used as the reference; its deviations are reported descriptively
(`results/oracle-direct.csv`). The R reference is built from bayesmeta's exact parts:

- mu moments: integral over tau of `cond.moment(tau)` against `dposterior(tau)` (R `integrate`, rel.tol 1e-12, split at
  posterior tau quantiles);
- mu and predictive quantiles: root of the integral of the conditional normal CDF (predictive: conditional variance
  plus tau^2) against `dposterior(tau)` (uniroot tol 1e-13); equal-tailed 2.5% / 97.5%;
- tau mean: integral of tau `dposterior(tau)`; tau quantiles: root of `pposterior(tau)`;
- bma-tau-priors model weights: marginal likelihood Z_m = integral of L(tau) p_m(tau), where L(tau) is the likelihood
  of tau with mu integrated out under the flat prior (the quantity the page's `_logMarginal` defines); weights
  Z_m / sum Z (equal prior model probabilities, as the page states). Self-check S2 requires bayesmeta's `dposterior`
  to equal L p_m / Z_m at three tau values (1e-9 relative);
- posterior mode of tau^2 (density on the tau^2 scale): 0 for the half-normal, half-Cauchy and uniform priors (their
  tau^2-scale density is unbounded at 0 because p(tau = 0) > 0 and L(0) > 0); for the inverse-gamma prior, `optimize`
  (tol 1e-14) around the maximum of a 4001-point log grid;
- bayesian-ma: `cond.moment(tau = sqrt(tau2))` with mu prior N(mu0, tau0^2); tau2 for "PM" is the canonical
  Paule-Mandel root of Q(tau2) = k - 1 (uniroot tol 1e-15; 0 when Q(0) <= k - 1 or k = 1), cross-checked against metafor
  `rma(method = "PM")`; P(mu < c) and P(|mu| < d) by `pnorm`.

Oracle self-checks (app-independent; any failure fails the gate): S1 an independent integration rule written for this
archive (composite 20-point Gauss-Legendre on u = log tau, panel width 0.25, u in [-30, 340] or up to log 5 for the uniform
prior, with the archive's own closed-form likelihood instead of bayesmeta) reproduces every integral-defined reference
within 1e-8 relative (B: per-prior mean and SD of mu, weights, mixture CDF at the reference 2.5% / 97.5% points; C: mean
and SD of mu, mean of tau, CDFs of mu, of the predictive distribution and of tau at the reference quantiles, and
P(tau <= t) against bayesmeta `pposterior` at three t) and the inverse-gamma tau^2 mode from the archive's own density
within 1e-7 (the accuracy limit of maximisation, about sqrt(machine epsilon)); S2 bayesmeta's `dposterior` equals
L p_m / Z_m at three tau values (1e-9); S3 the PM uniroot equals metafor within 1e-9; S4 bayesmeta `cond.moment` equals the
closed-form conjugate posterior within 1e-12. In the calibration run all 786 self-checks were within these bounds
except 3 tau^2-mode checks at 1.1e-9 to 1.2e-8 against the then bound of 1e-8 for that check, which led to the 1e-7 bound
for that check stated here (optimiser limit; set before any app result).

## 3. Corpus (`R/build_corpus.R` -> `corpus/corpus.json`)

Ten datasets (estimate, SE): k1 (k = 1); k2 (heterogeneous); k2h (two homogeneous studies, PM tau2 = 0); k3; k5 (the
repository's bayesian-ma fixture); k5z (tau2 = 0 edge: five identical estimates, Q = 0); k6 (the repository's
bayesian-mcmc fixture); k10; k4s (k = 4, large spread); lin9 (real data: Lin et al. 2021, Crit Care 25:122, CC BY 4.0,
hospital mortality, 9 trials, log odds ratio via metafor `escalc`, 0.5 added to the cells of the one trial with a zero
cell; licence evidence in `corpus/LICENCE_EVIDENCE.md`). No dataset shipped with bayesmeta or metafor is used (their
data licences were not confirmed as open).

- A (bayesian-ma): 10 datasets x 3 priors {N(0, 1), N(0, 100^2), N(0.3, 0.2^2)} x 3 tau2 rules {0, PM, manual 0.04};
  c = 0, d = 0.1 for the first two priors, c = 0.2, d = 0.05 for the third. 90 configurations.
- B (bma-tau-priors): the 10 datasets with the page's fixed six-prior panel (inputs as yi, vi = SE^2). k1 must be refused
  (page rule: >= 2 studies). 10 configurations.
- C (bayesian-mcmc): the 7 datasets with k >= 3 x tau prior scale {0.5, 1, 2} = 21 configurations, page defaults
  (10000 iterations after 2000 burn-in, 2 chains); plus k1, k2, k2h, which the page must refuse (rule: >= 3 studies).
  24 configurations.

### 3.2 Undefined quantities
With a flat prior on mu the likelihood of tau decays like tau^-(k-1); a prior with tail p(tau) ~ tau^-a gives a finite
posterior E[tau^2] (and hence finite posterior SD of mu) only when 2 - (k - 1) - a < -1. For k = 2 this fails for the
half-Cauchy (a = 2) and inverse-gamma(0.1, 0.1) (a = 1.2) priors, so the posterior SD of mu and the moment-based BMA SD
do not exist. For such a check the R reference is "infinite" and the check passes only if the page reports a non-finite
value (or no value). The model-averaged quantiles exist and are checked as usual.

## 4. Quantities and tolerances (`R/compare.R`)

| class | checks | tolerance |
|---|---|---|
| exact / closed form (all of A: page k exact; page mu, lo, hi; hook tau2PM, tau2, mu, sd, lo, hi, P(mu < c), P(-d < mu < d)) | 12 per configuration = 1080 | abs. deviation <= 1e-9 x max(1, abs(R)); k exact |
| integral over tau (B: per prior weight, mean mu, SD mu, tau^2 mode; BMA mean, SD, 2.5%, 97.5%) | 29 per configuration (+ number of models, exact) = 9 x 29 + 1 refusal = 262 | abs. deviation <= TOL_QUAD x max(1, abs(R)), TOL_QUAD = 1e-6 |
| Monte Carlo (C: mean, SD, 2.5%, 97.5% of mu; mean, 2.5%, 97.5% of tau; 2.5%, 97.5% predictive) | 9 per configuration = 189, plus 21 "k on every replicate" and 3 refusals | section 5 |

Justification of TOL_QUAD = 1e-6: these quantities are defined by integrals over tau that both bayesmeta and the page
must evaluate numerically. The reference is confirmed by an independent rule to 1e-8 (S1), so 1e-6 leaves two orders of
magnitude for the page's own integration while staying two orders below the page's 3-4 decimal display. The tau^2 mode
uses the same tolerance (the reference maximiser is accurate to about 1e-8).

## 5. Monte Carlo design (bayesian-mcmc)

For each C configuration the page is run 50 times (MC_REPS); replicate r (r = 1..50) pins `Date.now()` to 1000003 r, which
the page uses as the base seed of its chains (seeds pinned; reproducible bit for bit). For each quantity the statistic is
the replicate mean m; its Monte Carlo standard error is MCSE = SD over replicates / sqrt(50). A check passes iff
|m - R| <= c x MCSE + TOL_QUAD x max(1, |R|), with c = qt(1 - 0.05 / (2 N), 49), N = 189 (the number of Monte Carlo checks
in this corpus): a Bonferroni bound giving family-wise probability of a false failure <= 5% if the sampler is correct
(c = 3.932). The multiplier is computed from the pre-registered corpus, not from the captures. R-hat, ESS and the page's
"converged" label are reported descriptively (results/convergence-*.csv) and are not gated; their formulas are not
validated against an external implementation.

## 6. Gate

`Rscript R/validate.R` (archive root) rebuilds the oracle, scores the captures of the original pages and of the corrected
pages (`captured/original.json`, `captured/fixed.json`), runs the planted defects and compares all counts with
`expected/paper_values.json`. GATE PASS requires: every oracle self-check passes; corrected pages pass every check; every
planted defect is rejected (adds at least one failing check to the corrected capture); counts equal the expected file.
The original-page count is reported as found (it is not required to be N/N). `--recapture` re-runs the Node captures and
requires identical files.

## 7. Planted defects (applied to the corrected capture; each must be rejected)

- P1: bayesian-ma, page posterior mean of the configuration with the largest |mu| multiplied by (1 + 1e-8).
- P2: bayesian-ma, one configuration removed from the capture.
- P3: bayesian-mcmc, every replicate of mu_mean of the first non-refusal configuration shifted by +5 MCSE (so the
  replicate mean moves by 5 MCSE).
- P4: bma-tau-priors, BMA mean of the first non-refusal configuration shifted by 5 x TOL_QUAD x max(1, |R|).

## 8. Fix policy

Defects found are traced to a root cause, a failing test is written first in the allmeta repository, the fix is
committed on the local branch `f1000/p47-bayesma` (not pushed). The corrected pages are captured from that branch. Any
change to corpus, tolerance or checks after the first comparison is a post hoc amendment.

## Amendments

### A1 (3 Nov 2026; after the original capture was written, before any check had been scored)
`R/compare.R` as committed in 20711d3 did not parse (`NaN = NaN` used as a `switch()` label), so no score could be
produced. The label was quoted (`"NaN" = NaN`). No rule, tolerance, corpus item or check changed. The first score was
produced after this correction.
