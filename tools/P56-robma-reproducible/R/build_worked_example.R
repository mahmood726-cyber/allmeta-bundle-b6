# Worked example (PREREG section 7): Lin et al. 2021, Crit Care 25:122 (CC BY 4.0; corpus/LICENCE_EVIDENCE.md).
# Log odds ratios (steroid vs control) with metafor escalc; 0.5 added to the cells of trials with a zero cell (escalc default).
# Rounded to 4 decimals as in the main corpus. Writes corpus/worked_example.json (same structure as corpus.json).
suppressPackageStartupMessages({ library(jsonlite); library(metafor) })
w <- read.csv("corpus/worked_example_lin2021.csv")
es <- escalc("OR", ai = events_steroid, n1i = total_steroid, ci = events_control, n2i = total_control, data = w)
ds <- list(list(id = "W01_lin2021_logOR", kind = "worked", note = "Lin 2021 hospital mortality, log OR steroid vs control",
                yi = round(as.numeric(es$yi), 4), sei = round(sqrt(as.numeric(es$vi)), 4)))
writeLines(toJSON(list(datasets = ds, probes = list()), auto_unbox = TRUE, pretty = TRUE, digits = NA), "corpus/worked_example.json")
cat("worked example: k =", length(ds[[1]]$yi), "\n")
