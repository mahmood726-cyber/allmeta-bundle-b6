# Worked example (dataset lin9) - source and licence evidence

Source: Lin P, Zhao Y, Li X, Jiang F, Liang Z. Decreased mortality in acute respiratory distress syndrome patients
treated with corticosteroids: an updated meta-analysis of randomized clinical trials with trial sequential analysis.
Critical Care 2021;25:122. doi:10.1186/s13054-021-03546-0. PMID 33771216. PMCID PMC7995395.

Licence, read on the PMC article page https://pmc.ncbi.nlm.nih.gov/articles/PMC7995395/ on 3 Nov 2026:
"(c) The Author(s) 2021. Open Access This article is licensed under a Creative Commons Attribution 4.0 International
License, which permits use, sharing, adaptation, distribution and reproduction in any medium or format, as long as you
give appropriate credit to the original author(s) and the source, provide a link to the Creative Commons licence, and
indicate if changes were made." The page also states that the Creative Commons Public Domain Dedication waiver applies
to the data made available in the article unless otherwise stated in a credit line to the data.
PubMed/PMC licence metadata (queried 3 Nov 2026): licence type "CC BY 4.0", open access true.

Data (`worked_example_lin2021.csv`): per-trial hospital mortality (events / total), steroid vs control, for the 9
trials of the article's Fig. 2. The per-trial counts were transcribed from Fig. 2 in the P46 validation lane
(2 Nov 2026) and re-checked here against the article text on 3 Nov 2026: steroid events sum to 279 of 709 and control
events to 325 of 662, exactly the totals in the text ("39.4% (279 of 709 patients) and 49.1% (325 of 662 patients)"),
and every per-arm total equals the Table 1 sample size (Bernard 50/49, Meduri 1998 16/8, Annane 85/92, Steinberg 89/91,
Meduri 2007 63/28, Rezk 18/9, Tongyoo 98/99, Villar 139/138, Tomazini 151/148). No image or text of the article is
redistributed here.

Changes made (as required by CC BY): effects converted to log odds ratios (steroid vs control) with metafor `escalc`;
0.5 added to every cell of the one trial with a zero cell (Rezk 2013, 0 of 18 deaths with steroid).
