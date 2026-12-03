# bayes-ma-reproducible

Validation archive for three allmeta web pages for Bayesian random-effects meta-analysis with few studies, checked
against R **bayesmeta 3.5**:

- `bayesian-ma/` - conjugate normal prior on mu with tau2 plugged in (0, Paule-Mandel, or manual): posterior mean, SD,
  95% CrI, P(mu < c) and P(-d < mu < d);
- `bayesian-mcmc/` - Gibbs sampler (theta_i, mu) with a Metropolis step for tau; mu ~ N(0, 1000^2), tau ~ half-normal:
  posterior mean, SD and 95% CrI of mu, mean and 95% CrI of tau, 95% posterior predictive interval;
- `bma-tau-priors/` with `shared/bma-tau.js` - flat prior on mu, six tau priors (half-normal 0.5 and 1, half-Cauchy 0.5
  and 1, inverse-gamma(0.1, 0.1) on tau^2, uniform(0, 5) on tau): per-prior weights, posterior mean / SD of mu and
  posterior mode of tau^2; model-averaged mean, SD and 95% CrI.

Source: allmeta commit 72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1 (original). Corrected: commit
72c1b66afada0075929abd2c7e40411af8e41cd8 on the local branch `f1000/p47-bayesma` (not pushed); only `shared/bma-tau.js`
and the footer text of `bma-tau-priors/index.html` changed (`app/fix.patch`, which also adds the regression test
`hub/shared/tests/bma-tau-exact.node.cjs`).

## One command

    Rscript --no-environ R/validate.R              # rebuilds the R reference (about 10 min), scores both captures,
                                                   # runs the planted defects, checks expected/paper_values.json
    Rscript --no-environ R/validate.R --recapture  # also re-runs the page captures in Node.js (about 10 min each)
                                                   # and requires byte-identical output

Exit status 0 = GATE PASS. Version checks fail closed (R 4.6.0, bayesmeta 3.5, metafor 5.2.1, jsonlite 2.0.0);
packages are read from `../Rlib` or from the folder named in the environment variable `P47_RLIB`. Node.js 24 is used
for captures.

## Result (3 Nov 2026)

| | original pages (72fe82d) | corrected pages (72c1b66) |
|---|---|---|
| bayesian-ma (closed form, 1e-9) | 1,080 of 1,080 | 1,080 of 1,080 |
| bayesian-mcmc (Monte Carlo bound; k, refusals) | 213 of 213 | 213 of 213 |
| bma-tau-priors (integrals, 1e-6; refusal; model count) | 17 of 262 | 262 of 262 |
| all checks | 1,310 of 1,555 | 1,555 of 1,555 |

Oracle self-checks 786 of 786; planted defects 4 of 4 rejected (P1 bayesian-ma mean x (1 + 1e-8); P2 one configuration
removed; P3 MCMC mean + 5 MCSE; P4 BMA mean + 5e-6). No post hoc amendment (A1 corrected a parse error in the scoring
script before any score). Largest standardised MCMC deviation |mean - R| / MCSE = 2.42 (bound 3.932).
`results/gate_counts.json`, `results/checks-*.csv`, `expected/paper_values.json`.

### Defects found and corrected (bma-tau-priors only; `results/failures-original.csv`)

1. The marginal likelihood and posterior moments were integrated by Simpson's rule on a tau^2 grid whose tau^2 = 0 node was
   set to 0 although the tau^2-scale prior density has an integrable 1/(2 tau) singularity there, and the grid stopped at
   25 var(y) + 0.5, truncating priors such as uniform(0, 5) on tau. Model weights were off by up to 4.9% (relative to
   max(1, |R|)), per-prior means by up to 5.8% and SDs by up to 78%.
2. The reported "posterior mode" of tau^2 was the first non-zero grid node when the mode is 0 (half-normal, half-Cauchy and
   uniform priors).
3. The 95% CrI was mean +/- 1.96 SD of the model-averaged mixture, not its 2.5% / 97.5% quantiles (bounds off by up to
   0.55).
4. With k = 2 and a half-Cauchy or inverse-gamma(0.1, 0.1) prior the posterior SD of mu does not exist under the flat prior
   on mu; the page reported a finite value (8 checks).
5. (Found in the first corrected version.) Pruning quadrature nodes on posterior weight alone dropped tail nodes that carry
   the second moment of mu (inverse-gamma, k = 3: SD 1% low).

bayesian-ma and bayesian-mcmc passed every check unchanged.

### Worked example (Lin et al. 2021, 9 trials, hospital mortality; `results/worked_example.csv`)

Odds ratio steroid vs control: bayesian-ma with N(0, 100^2) prior and Paule-Mandel tau2 = 0.1386: 0.653 (95% CrI
0.456-0.936), equal to bayesmeta to 1e-14. bayesian-mcmc (half-normal 0.5, mean of 50 runs): 0.677 (0.490-0.896),
predictive 0.359-1.186; bayesmeta 0.677 (0.490-0.898), predictive 0.357-1.188. bma-tau-priors corrected: 0.674
(0.479-0.902), equal to the reference; original page 0.638 (0.417-0.978).

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration (3 Nov 2026, commit 20711d3, before any app-vs-R result) and amendments |
| app/original, app/fixed | page snapshots with every script they load (`SOURCE_SHA256` lists hashes and commit) |
| app/fix.patch | `git diff` original -> corrected (engine, page footer, regression test) |
| corpus/ | `build_corpus.R` output `corpus.json`; worked-example counts and `LICENCE_EVIDENCE.md` |
| harness/ | `page.cjs` (loads each page's own scripts in a Node vm with a minimal document), `run_app.cjs`, `mk_snapshot.cjs` |
| R/ | `common.R` (pins, tolerances), `build_corpus.R`, `oracle.R`, `compare.R`, `validate.R`, `make_values.R` |
| refs/oracle.json | R reference values |
| captured/ | page outputs (original, corrected); MCMC: 50 replicates per configuration |
| results/ | per-check tables, summaries, oracle self-checks, bayesmeta DIRECT comparison, convergence, worked example |
| expected/paper_values.json | numbers used in the paper, each with its source file |
| MANIFEST.sha256, verify_archive.py | inventory and its checker (`python -I verify_archive.py`) |

## Reference values

Built from bayesmeta's exact parts: the marginal posterior density / distribution function of tau and the closed-form
conditional moments of mu given tau (`cond.moment`), combined by R `integrate` (rel.tol 1e-12) and `uniroot`. bayesmeta's
own marginal of mu (the DIRECT discrete mixture, default accuracy) is not used as the reference: over this corpus it
differs from the quadrature by a median of 5e-5 and up to 0.18 (posterior SD of mu, inverse-gamma prior, k = 3, where the
integrand decays like tau^-1.2); see `results/oracle-direct.csv`. An independent Gauss-Legendre rule on log tau with the
archive's own likelihood reproduces every integral to within 1e-8 (self-checks S1). Paule-Mandel tau2 is the root of
Q(tau2) = k - 1, cross-checked with metafor.

Tolerances (PREREG section 4): closed-form quantities 1e-9 x max(1, |R|); integrals over tau 1e-6 x max(1, |R|); MCMC:
mean of 50 seeded replicate runs within 3.932 Monte Carlo standard errors (Bonferroni over 189 checks, family-wise false
failure <= 5%) plus 1e-6.

## Limits

- R-hat, ESS and the MCMC page's "converged" label are reported, not validated; the page's ESS is computed on the
  concatenated chains. At the page defaults (10000 iterations, 2 chains) the page labels most replicates for k = 10 and
  for the 9-trial worked example "not converged" (ESS of tau < 400), although its summaries agree with bayesmeta.
- bayesian-ma treats tau2 as known (plug-in); its CrI is conditional on tau2, as the page states.
- The MCMC page offers only a half-normal tau prior and a fixed N(0, 1000^2) prior on mu; bma-tau-priors offers only its
  fixed six-prior panel (custom priors through the JavaScript API were not validated).
- Not validated: plots, downloads, the shared-study bus, TruthCert receipts, "Verify in R", and UI-only scripts not
  loaded by the harness (`shared/toast.js`, `hub/shared/a11y-landmarks.js`, `hub/shared/results-export.js`,
  `hub/shared/chart-export-auto.js`).
- The repository's own MCMC fixture (`bayesian-mcmc/tests/fixtures/mcmc-oracle.json`) takes its 95% intervals from the
  bayesmeta summary table, which gives shortest intervals (e.g. tau lower bound 0), while the page reports equal-tailed
  intervals; this archive uses equal-tailed quantiles.
- No dataset shipped with bayesmeta or metafor was used (data licences not confirmed open).

## Licences

Archive: MIT. allmeta page snapshots: MIT (allmeta repository licence). Worked-example data: Lin et al. 2021, Crit Care
25:122, CC BY 4.0 (`corpus/LICENCE_EVIDENCE.md`); only per-trial counts are included, with the changes listed there.
