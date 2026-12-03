# Worked example - source and licence evidence

Source: Lin P, Zhao Y, Li X, Jiang F, Liang Z. Decreased mortality in acute respiratory distress syndrome patients
treated with corticosteroids: an updated meta-analysis of randomized clinical trials with trial sequential analysis.
Critical Care 2021;25:122. doi:10.1186/s13054-021-03546-0. PMCID PMC7995395.

Licence, read on the PMC article page (pmc.ncbi.nlm.nih.gov/articles/PMC7995395/) on 3 Nov 2026 by the P56 lane:
the page states that the article is open access and licensed under a Creative Commons Attribution 4.0 International
License (CC BY 4.0).

Data (`worked_example_lin2021.csv`): per-trial hospital mortality (events / total), steroid vs control, for the 9 trials
of the article's Fig. 2. The counts are copied from the P47 validation archive (bayes-ma-reproducible, commit
20711d3a8b544a60e5b52de15ac34d28fa36cf47), where they were transcribed from Fig. 2 (P46 lane) and checked against the
article text. Re-checked here on 3 Nov 2026 against the text read on the PMC page: steroid events sum to 279 of 709
and control events to 325 of 662, the totals given in the text. The per-trial split was not re-read from the figure
image in this lane. No image or text of the article is redistributed.

Changes made (as required by CC BY): log odds ratios (steroid vs control) with metafor `escalc`; 0.5 added to every cell
of the one trial with a zero cell (Rezk 2013); estimates and standard errors rounded to 4 decimals.
