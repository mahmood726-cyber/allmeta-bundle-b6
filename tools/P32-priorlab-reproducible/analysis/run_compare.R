# Development/pinning helper: compare a capture with the archived reference and print per-quantity counts.
#   Rscript --no-environ analysis/run_compare.R <variant> [<R library>]      (run from the archive root)
# Writes results/table-<variant>.csv and results/failures-<variant>.csv. validate.R repeats this against a fresh refit.
args <- commandArgs(TRUE)
if (length(args) > 1) .libPaths(c(args[2], .libPaths()))
suppressPackageStartupMessages(library(jsonlite))
source("analysis/compare.R")
v <- args[1]
corpus <- fromJSON("data/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("data/reference.json", simplifyVector = FALSE)
app <- fromJSON(file.path("results", paste0("app-", v, ".json")), simplifyVector = FALSE)
ch <- compare_app(corpus, ref, app)
s <- summarise_checks(ch)
write.csv(s, file.path("results", paste0("table-", v, ".csv")), row.names = FALSE)
write.csv(ch[!ch$pass, ], file.path("results", paste0("failures-", v, ".csv")), row.names = FALSE)
print(s, row.names = FALSE)
cat(sprintf("%s: %d/%d checks pass\n", v, sum(ch$pass), nrow(ch)))
