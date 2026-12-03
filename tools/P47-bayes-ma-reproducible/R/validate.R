# One-command gate:  Rscript --no-environ R/validate.R [--no-oracle] [--recapture]     (run from the archive root)
# Rebuilds the R reference, scores the captured original and corrected pages, runs the planted defects,
# compares the counts with expected/paper_values.json and exits non-zero on any discrepancy.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
check_versions()
args <- commandArgs(TRUE)
if (!"--no-oracle" %in% args) { source("R/oracle.R", local = new.env()) }
source("R/compare.R")
corpus <- fromJSON("corpus/corpus.json", simplifyVector = TRUE, simplifyDataFrame = FALSE)
ref <- fromJSON("refs/oracle.json", simplifyVector = TRUE, simplifyDataFrame = FALSE)
dir.create("results", showWarnings = FALSE)
status <- 0L
summ <- function(ch) aggregate(cbind(checks = 1, passed = pass) ~ app + type, data = transform(ch, pass = as.integer(pass)), FUN = sum)
self <- read.csv("results/oracle-selfchecks.csv")
cat(sprintf("oracle self-checks (app-independent): %d/%d\n", sum(self$pass), nrow(self)))
if (!all(self$pass)) status <- 1L
cat(sprintf("Monte Carlo checks: N = %d, multiplier c = %.4f\n", mc_count(corpus), mc_mult(corpus)))
if ("--recapture" %in% args) {                 # re-run the page captures and require byte-identical output
  for (v in c("original", "fixed")) {
    tmp <- file.path(tempdir(), paste0(v, ".json"))
    rc <- system2("node", c("harness/run_app.cjs", file.path("app", v), "corpus/corpus.json", tmp), stdout = FALSE, stderr = FALSE)
    same <- rc == 0 && identical(readLines(tmp, warn = FALSE), readLines(file.path("captured", paste0(v, ".json")), warn = FALSE))
    cat(sprintf("recapture %-8s: %s\n", v, if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
  }
}
score <- function(variant) {
  f <- file.path("captured", paste0(variant, ".json"))
  if (!file.exists(f)) { cat("MISSING capture:", f, "\n"); status <<- 1L; return(NULL) }
  cap <- fromJSON(f, simplifyVector = TRUE, simplifyDataFrame = FALSE)
  ch <- compare(cap, ref, corpus)
  write.csv(ch, file.path("results", paste0("checks-", variant, ".csv")), row.names = FALSE)
  write.csv(summ(ch), file.path("results", paste0("summary-", variant, ".csv")), row.names = FALSE)
  write.csv(convergence(cap, corpus), file.path("results", paste0("convergence-", variant, ".csv")), row.names = FALSE)
  cat(sprintf("%-9s %d/%d checks passed\n", variant, sum(ch$pass), nrow(ch)))
  for (a in unique(ch$app)) cat(sprintf("    %-15s %d/%d\n", a, sum(ch$pass[ch$app == a]), sum(ch$app == a)))
  list(ch = ch, cap = cap)
}
orig <- score("original"); fixed <- score("fixed")
if (!is.null(fixed) && !all(fixed$ch$pass)) status <- 1L

## Planted defects (PREREG section 7): each must add failing checks to the corrected capture
plants <- list()
if (!is.null(fixed)) {
  base <- fixed$cap; nf0 <- sum(!fixed$ch$pass)
  ids <- names(ref$A); pA <- ids[which.max(sapply(ids, function(i) abs(ref$A[[i]]$mu)))]
  pC <- names(ref$C)[!sapply(ref$C, function(x) isTRUE(x$refusal))][1]
  pB <- names(ref$B)[!sapply(ref$B, function(x) isTRUE(x$refusal))][1]
  P1 <- base; P1$A[[pA]]$page$mu <- num(P1$A[[pA]]$page$mu) * (1 + 1e-8)
  P2 <- base; P2$A[[names(base$A)[1]]] <- NULL
  P3 <- base
  mcse <- fixed$ch$mcse[fixed$ch$id == pC & fixed$ch$quantity == "mu_mean"]
  P3$C[[pC]] <- lapply(P3$C[[pC]], function(x) { x$mu_mean <- num(x$mu_mean) + 5 * mcse; x })
  P4 <- base; P4$B[[pB]]$muHat <- num(P4$B[[pB]]$muHat) + 5 * TOL_QUAD * max(1, abs(ref$B[[pB]]$bma$mu))
  lab <- c(P1 = paste0("bayesian-ma page mu x (1+1e-8) [", pA, "]"), P2 = paste0("configuration removed [", names(base$A)[1], "]"),
           P3 = paste0("MCMC mu_mean + 5 MCSE [", pC, "]"), P4 = paste0("BMA mean + 5 TOL_QUAD [", pB, "]"))
  for (nm in names(lab)) {
    ch <- compare(get(nm), ref, corpus); nf <- sum(!ch$pass); rej <- nf > nf0
    plants[[nm]] <- list(rejected = rej, failed_checks = nf)
    cat(sprintf("planted %s (%s): %s (%d failing checks)\n", nm, lab[[nm]], if (rej) "REJECTED" else "NOT REJECTED", nf))
    if (!rej) status <- 1L
  }
  cat(sprintf("PLANTED DEFECTS: %d/%d rejected\n", sum(sapply(plants, `[[`, "rejected")), length(plants)))
}
cnt <- function(x) if (is.null(x)) NULL else list(passed = sum(x$ch$pass), total = nrow(x$ch))
counts <- list(original = cnt(orig), fixed = cnt(fixed),
               oracle_selfchecks = list(passed = sum(self$pass), total = nrow(self)),
               planted = lapply(plants, function(p) p$rejected))
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE), "results/gate_counts.json")
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE), toJSON(counts, auto_unbox = TRUE))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
} else { cat("expected/paper_values.json missing\n"); status <- 1L }
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
