# pin_expected.R — writes expected/paper_values.json from results/table-<variant>.csv and results/failures-fixed.csv
# (run once after run_compare.R; validate.R then requires a fresh comparison to reproduce every count exactly).
suppressPackageStartupMessages(library(jsonlite))
dir.create("expected", showWarnings = FALSE)
meta <- list(original = list(label = "Original page", commit = "priorlab master 845b010"),
             fixed = list(label = "Fixed page", commit = "priorlab branch f1000/p32-priorlab"))
out <- list()
for (v in names(meta)) {
  s <- read.csv(file.path("results", paste0("table-", v, ".csv")), stringsAsFactors = FALSE)
  out[[v]] <- c(meta[[v]], list(checks = sum(s$checks), passed = sum(s$passed),
    by_quantity = setNames(lapply(seq_len(nrow(s)), function(i) list(checks = s$checks[i], passed = s$passed[i])), s$quantity)))
}
f <- read.csv("results/failures-fixed.csv", stringsAsFactors = FALSE)
out$fixed$failing_configurations <- sort(unique(f$id))
write_json(out, "expected/paper_values.json", auto_unbox = TRUE, pretty = TRUE)
cat(sprintf("original %d/%d; fixed %d/%d; fixed failing configurations: %d\n", out$original$passed, out$original$checks,
            out$fixed$passed, out$fixed$checks, length(out$fixed$failing_configurations)))
