# metaBMA 0.6.9 cross-check of the oracle's log marginal likelihoods (PREREG 3.3). Loads rstan (> 300 MB): run under the
# shared heavy-job lock. Writes results/metaBMA-crosscheck.csv; R/validate.R reads it (gated rows: synthetic datasets).
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(metaBMA) })
check_versions()
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)
MBNAMES <- c(H0FE = "fixed_H0", H1FE = "fixed_H1", H0RE = "random_H0", H1RE = "random_H1")
rows <- list()
for (d in corpus$datasets) {
  y <- unlist(d$yi); se <- unlist(d$sei); o <- ref$datasets[[d$id]]
  mb <- tryCatch(metaBMA::meta_bma(y, se, d = metaBMA::prior("norm", c(mean = 0, sd = 1)),
                   tau = metaBMA::prior("norm", c(mean = 0, sd = 1), lower = 0),
                   logml = "integrate", summarize = "integrate", rel.tol = .Machine$double.eps^0.5)$logml,
                 error = function(e) { cat("metaBMA error", d$id, conditionMessage(e), "\n"); NULL })
  for (m in names(MBNAMES)) {
    val <- if (is.null(mb) || !(MBNAMES[[m]] %in% names(mb))) NA_real_ else unname(mb[[MBNAMES[[m]]]])
    r <- o$logml[[m]]; tol <- 1e-6 * max(1, abs(val), na.rm = TRUE)
    rows[[length(rows) + 1]] <- data.frame(dataset = d$id, kind = d$kind, model = m, oracle = r, metaBMA = val,
      absdiff = abs(r - val), tol = tol, pass = isTRUE(is.finite(val) && abs(r - val) <= tol), gated = d$kind == "synthetic")
  }
}
mbt <- do.call(rbind, rows)
write.csv(mbt, "results/metaBMA-crosscheck.csv", row.names = FALSE)
cat(sprintf("metaBMA cross-check: gated (synthetic) %d/%d; all datasets (descriptive) %d/%d\n",
            sum(mbt$pass & mbt$gated), sum(mbt$gated), sum(mbt$pass), nrow(mbt)))
