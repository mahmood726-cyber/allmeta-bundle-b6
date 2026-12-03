# Descriptive tables (not part of the gate): failure attribution for the original page, and run times.
#   Rscript --no-environ R/make_tables.R      (after R/validate.R)
suppressPackageStartupMessages(library(jsonlite))
cause <- function(r) {
  if (grepl("^no result", r$note)) return("F1 no result within 120 s (runaway refinement: absolute tolerance on a large likelihood)")
  if (r$item == "D3") return("F3 quadrature helper misses an off-centre narrow peak (initial 5-point rule)")
  if (r$quantity == "R script API") return("F4 R script uses RoBMA(y, se), rejected by RoBMA 4.0.0")
  if (grepl("H0FE", r$quantity) && (is.na(r$app) || r$app %in% c("NA", "0.000e+0"))) return("F2b natural-scale H0FE likelihood underflows to 0")
  "F2 quadrature error on a small or narrow likelihood (absolute tolerance; tau peak not sampled)"
}
out <- list()
for (v in c("original_prereg-harness", "original")) {
  ch <- read.csv(file.path("results", paste0("checks-", v, ".csv")), stringsAsFactors = FALSE)
  f <- ch[!ch$pass, ]
  if (nrow(f)) { f$cause <- vapply(seq_len(nrow(f)), function(i) cause(f[i, ]), ""); f$failing <- 1L; a <- aggregate(failing ~ cause + item, data = f, FUN = sum)
    a$capture <- v; out[[v]] <- a[, c("capture", "cause", "item", "failing")] }
}
fa <- do.call(rbind, out); fa <- fa[order(fa$capture, fa$cause, fa$item), ]
write.csv(fa, "results/failure_attribution.csv", row.names = FALSE)
print(aggregate(failing ~ capture + cause, data = fa, FUN = sum))
tm <- list()
for (v in c("original_prereg-harness", "fixed_prereg-harness", "original", "fixed")) {
  f <- file.path("captured", paste0(v, ".timing.json")); if (!file.exists(f)) next
  t <- fromJSON(f, simplifyVector = FALSE)
  for (id in names(t)) tm[[length(tm) + 1]] <- data.frame(capture = v, item = id, runs_finished = length(t[[id]]),
    median_ms = if (length(t[[id]])) median(unlist(t[[id]])) else NA_real_)
}
tt <- do.call(rbind, tm); write.csv(tt, "results/timing.csv", row.names = FALSE)
cat("timing rows:", nrow(tt), "\n")
