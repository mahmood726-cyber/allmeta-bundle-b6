# PriorLab in the browser: validation against the R package SHELF

Validated page: `app/priorlab.html` of https://github.com/mahmood726-cyber/priorlab — the original page at master commit
`845b010e59c98ea05b434164b9387ea1af13c49b` (`app/original/`) and the corrected page at commit
`9c8601447229d158c099ae1e078fff8fc8a0fe44`, head of branch `f1000/p32-priorlab` (`app/fixed/`; not merged upstream at archive
build time). Byte identity with the git blobs: `app/source-manifest.json`. Series release: allmeta v1.10.0, https://github.com/mahmood726-cyber/allmeta/releases/tag/v1.10.0; DOI
10.5281/zenodo.24515927.

## What is validated

Reference: **R 4.6.0, SHELF 1.13.0** (jsonlite 2.0.0 reads and writes JSON). Quantities: `fitdist()` parameters and sums of
squares for the nine families normal, Student-t, gamma, log-normal, log Student-t, beta and the three mirror families (SHELF's
skew-normal and histogram fits are not offered by the page and are out of scope); the best-fitting family (smallest sum of
squares over those nine); fitted quantiles, probabilities and densities (`expertquantiles()`, `expertprobs()`,
`expertdensity()`, as used by `feedback()`, `plinearpool()` and `plotfit()`) and SHELF's printed `feedback()` table at 3
significant digits; the linear pool (`plinearpool()`, `qlinearpool()` and the weighted density); refusals; the roulette
conversion of SHELF's `elicit()`; and the R code the page exports. Out of scope: the Python package, the page's Advanced tab,
logarithmic pooling, the prior-posterior preview and the half-Cauchy family.

Corpus (pre-registered in `PREREG.md`, committed before any result; `R/corpus.R`): SHELF's own help-page examples and the
page's three built-in examples; a grid of 10 generating distributions x 4 probability schemes x 2 limit settings x exact or
2-significant-digit values (160 configurations); 10 roulette chip allocations; 12 infeasible-input probes; the MYPAN worked
example; 650 pools of 2 or 3 experts plus 2 weight probes. 197 single-expert configurations and 652 pool configurations;
none excluded.

Two scopes are compared, each against SHELF: (1) the page's distribution and pooling functions evaluated at **SHELF's fitted
parameters** (closed form; tolerance 1e-9 relative to max(1, |R|)); (2) the page's **own** Nelder-Mead fits and everything
computed from them (iterative; tolerance 1e-6). Exact agreement is required for refusals, fitted-family patterns, the best
family and the families used in pools.

## Results

| Page | Checks passed |
|---|---|
| Original (845b010) | 126272/353550 |
| Fixed (9c86014) | 352108/353550 |

Fixed page: every closed-form and exact check passes (186,344/186,344; largest difference 1.5e-11) and every exported R
density reproduces the page's density (largest difference 7.8e-14). The 1,442 failures are all iterative checks in 11
configurations: three beta fits whose least-squares problem is exactly symmetric in the two shape parameters (Beta(0.8, 0.8)
quantiles at 5/25/50/75/95%, exact and rounded, and Student-t quantiles inside symmetric limits) and the eight pools that
contain one of them. SHELF starts these fits with equal shapes, so Nelder-Mead's first simplex has two vertices with
mathematically equal objective values; R's two values differ only by rounding (at most 1.25e-14 relative;
`results/tie-diagnostic.csv`), and the page breaks the tie the other way. Both reach the same minimum (sums of squares agree,
1214/1214, largest difference 2.4e-12) at different points on a flat valley (parameters differ by up to 2.9e-5). In the
other 18 of the 21 symmetric problems the page's fit agrees with SHELF's within tolerance. The pre-registered tolerance was not changed. Per-quantity tables:
`results/table-original.csv`, `results/table-fixed.csv`; every failing check: `results/failures-*.csv`.

Amendment 1 (`PREREG.md`): in 11 cells SHELF's printed `feedback()` table gives P(X <= upper limit) = 0 for the mirror log
Student-t, contradicting SHELF's own `expertprobs()` (1); these cells are compared only with `expertprobs()`.

## Faults found in the original page and corrected

| Fault | Effect |
|---|---|
| Fitting by moment shortcuts (median, IQR/1.349), not SHELF's least squares; 5% and 95% judgements ignored in the parameters | parameters 6/2428 within 1e-6 |
| Best fit chosen by Kolmogorov-Smirnov distance; Student-t degrees of freedom chosen from {1,2,3,5,10,20,30} | best family 24/183 |
| Normal CDF by Abramowitz-Stegun 7.1.26 (error about 1.5e-7); Student-t CDF wrong for some parameters (values near 1e29) | fitted probabilities at SHELF parameters 238/7437 |
| Only five fixed probabilities (5/25/50/75/95%) and no parameter limits | 141 of 197 single-expert configurations cannot be entered |
| Roulette: interpolated bin midpoints instead of SHELF's right-edge cumulative shares | roulette values 0/51 |
| No feedback quantiles, pooled CDF or pooled quantiles; linear pool added densities evaluated on each expert's own grid | pooled CDF and quantiles 0/7764 |
| No infeasible-input checks matching SHELF's (descending probabilities, limits, t df) | refusals 55/199 |
| Plotly loaded from a CDN (page not usable offline); parameters exported rounded to 6 decimals; "SHA-256" was a djb2 hash | — |

Found during validation of the corrected page and fixed (test first): a compensated sum turned Inf + finite into NaN, so the
pooled density was NaN where an expert density is infinite (Beta shape < 1 at a limit).

## Reproduce

Requirements: R 4.6.0 with exactly SHELF 1.13.0 and jsonlite 2.0.0 (and SHELF's dependencies); no network access. From the
archive root:

```text
Rscript validate.R [<R library holding SHELF 1.13.0>]
Rscript analysis/verify_archive.R [<R library>]
Rscript analysis/test_safeguards.R [<R library>]
```

`validate.R` refuses other versions; SHA-256 checks every file against `SOURCE_SHA256.json`; refits the whole SHELF reference
from scratch (`R/corpus.R` into `.validate-work/`, about 5 minutes) and requires it to equal `data/reference.json` within 1e-9;
compares the archived page captures with the fresh reference (`analysis/compare.R`); and requires every per-quantity count and
the set of failing configurations to equal `expected/paper_values.json`. An existing `.validate-work/` is refused. With
`--recapture` (Node.js on PATH) it also re-runs both pages and requires identical captures. The last line is:

```text
VALIDATION PASS: original 126272/353550, fixed 352108/353550 checks pass; every count equals expected/paper_values.json
```

Fresh run: `validate.R` on a `git archive` copy of this repository (22 Oct 2026, R 4.6.0, SHELF 1.13.0) refitted the reference
in 226 seconds, found it identical to `data/reference.json` (largest difference 0) and printed the line above
(`results/fresh-validate-git-archive.log`; local paths replaced by tokens).

`test_safeguards.R` plants defects and requires the gate to fail for each (`results/test_safeguards.log`): an app value
multiplied by 1 + 1e-8, a configuration and a pool dropped, a reference value multiplied by 1 + 1e-8, a different SHELF version.

## How the page was run

`analysis/capture.cjs` executes the page's own inline `<script>` blocks, in document order, in a Node.js `vm` context with a
minimal simulated document built from the page's HTML (`analysis/load_page.cjs`); inputs go through the page's own form fields,
roulette state and fitting, feedback, pooling and export functions. The original page's CDN script (Plotly) is replaced by a
no-op stub. Browser rendering is not part of these counts; the figures were captured in Microsoft Edge (see `figures/`).

## Limits

- One machine, R 4.6.0 on Windows; SHELF and jsonlite binaries were built under R 4.6.1 (CRAN Windows binaries).
- Node.js v24.13.0 was used for the captures; other JavaScript engines may differ in the last bit of `Math.exp`/`Math.log`.
- Nelder-Mead results can differ in the last digits whenever an exact tie occurs (see Results); users needing SHELF's exact
  vertex should refit in R (the page exports the `fitdist()` call).
- The MYPAN quantities were read from published 50% and 90% intervals as 5/25/75/95% quantiles; that they are equal-tailed is
  supported by a beta with the published mean and SD (0.63, 0.19), whose quantiles are 0.291, 0.497, 0.779 and 0.911
  (`results/worked-example.json`).

## Layout

`app/` page snapshots, source manifest, PriorLab licence. `data/` corpus and SHELF reference. `results/` page captures,
comparison tables and failure lists, diagnostics, safeguard log, worked example. `expected/` pinned counts. `R/corpus.R` corpus
and reference. `analysis/` capture, comparison, verification, safeguard and diagnostic code. `figures/` capture script, PNG and
TIFF figures and their check. MIT applies to the archive tooling (`LICENSE`).
