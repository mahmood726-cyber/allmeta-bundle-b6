# One-command gate:  Rscript --no-environ R/validate.R [--recapture] [--metabma]      (run from the archive root)
# Rebuilds the corpus and the deterministic R reference, scores the captured original and corrected pages (tiers D, Q,
# display, spec, repeat), runs the planted defects, scores the stored RoBMA runs (tier S) when present, compares the
# counts with expected/paper_values.json and exits non-zero on any discrepancy.
#   --recapture  re-runs both page captures in Node.js and requires identical output
#   --metabma    re-runs the metaBMA cross-check (loads rstan; > 300 MB)
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
check_versions()
args <- commandArgs(TRUE)
status <- 0L
if (file.exists("COMMIT")) cat("archive copy of commit", readLines("COMMIT", warn = FALSE)[1], "\n")
corpus_before <- if (file.exists("corpus/corpus.json")) readLines("corpus/corpus.json", warn = FALSE) else NULL
source("R/build_corpus.R", local = new.env())
if (!identical(corpus_before, readLines("corpus/corpus.json", warn = FALSE))) { cat("corpus rebuilt: DIFFERS from the committed corpus\n"); status <- 1L }
source("R/build_worked_example.R", local = new.env())
source("R/oracle.R", local = new.env())
if ("--metabma" %in% args) source("R/oracle_metabma.R", local = new.env())
source("R/compare.R")
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("refs/oracle.json", simplifyVector = FALSE)

## oracle self-checks (app-independent), including the gated metaBMA rows
self <- read.csv("results/oracle-selfchecks.csv")
mbt <- if (file.exists("results/metaBMA-crosscheck.csv")) read.csv("results/metaBMA-crosscheck.csv") else NULL
n_self <- nrow(self) + (if (is.null(mbt)) 0 else sum(mbt$gated)); p_self <- sum(self$pass) + (if (is.null(mbt)) 0 else sum(mbt$pass & mbt$gated))
if (is.null(mbt)) { cat("MISSING results/metaBMA-crosscheck.csv\n"); status <- 1L }
cat(sprintf("oracle self-checks (app-independent): %d/%d  (metaBMA, all datasets, descriptive: %s)\n", p_self, n_self,
            if (is.null(mbt)) "missing" else sprintf("%d/%d", sum(mbt$pass), nrow(mbt))))
if (p_self != n_self) status <- 1L

# Captures: <v>_prereg-harness.json = pre-registered harness (vm context, harness of commit 654e93d), scored as
# pre-registered (amend = FALSE); <v>.json = harness amendment A3 (main context), scored with amendments A1, A2.
# --recapture re-runs the A3 captures only (the vm-context captures are timing-dependent near the 120 s limit).
if ("--recapture" %in% args) {
  for (v in c("original", "fixed", "worked_original", "worked_fixed")) {
    tmp <- file.path(tempdir(), paste0(v, ".json"))
    app <- file.path("app", sub("worked_", "", v)); cf <- if (grepl("^worked_", v)) "corpus/worked_example.json" else "corpus/corpus.json"
    rc <- system2("node", c("harness/run_app.cjs", app, cf, tmp, "main"), stdout = FALSE, stderr = FALSE)
    same <- rc == 0 && identical(readLines(tmp, warn = FALSE), readLines(file.path("captured", paste0(v, ".json")), warn = FALSE))
    cat(sprintf("recapture %-8s: %s\n", v, if (same) "identical" else "DIFFERS")); if (!same) status <- 1L
  }
}
tiers <- c("D", "Q", "display", "spec", "repeat")
tab <- function(ch) setNames(lapply(tiers, function(t) list(passed = sum(ch$pass[ch$tier == t]), total = sum(ch$tier == t))), tiers)
score <- function(variant, amend) {
  f <- file.path("captured", paste0(variant, ".json"))
  if (!file.exists(f)) { cat("MISSING capture:", f, "\n"); status <<- 1L; return(NULL) }
  ch <- compare(fromJSON(f, simplifyVector = FALSE), ref, corpus, amend = amend)
  write.csv(ch, file.path("results", paste0("checks-", variant, ".csv")), row.names = FALSE)
  t <- tab(ch)
  cat(sprintf("%-25s %d/%d checks passed (%s; %d ties listed)\n", variant, sum(ch$pass), nrow(ch),
      paste(sapply(tiers, function(x) sprintf("%s %d/%d", x, t[[x]]$passed, t[[x]]$total)), collapse = ", "), sum(ch$tie)))
  ch
}
cat("-- as pre-registered (harness and comparison of commit 654e93d):\n")
orig_pre <- score("original_prereg-harness", FALSE)
fixed_pre <- if (file.exists("captured/fixed_prereg-harness.json")) score("fixed_prereg-harness", FALSE) else NULL
cat("-- with post hoc amendments A1-A3 (PREREG.md):\n")
orig <- score("original", TRUE)
fixed <- if (file.exists("captured/fixed.json")) score("fixed", TRUE) else NULL
final <- if (is.null(fixed)) orig else fixed
if (!is.null(final) && !all(final$pass)) status <- 1L
# secondary, descriptive: Q checks that would also pass at 1e-9
desc9 <- function(ch) { q <- ch[ch$tier == "Q", ]; a <- suppressWarnings(as.numeric(q$app)); r <- suppressWarnings(as.numeric(q$ref))
  sum(is.finite(a) & is.finite(r) & abs(a - r) <= 1e-9 * pmax(1, abs(r))) }

## worked example (reported separately; not part of the gate counts)
worked <- list()
if (file.exists("refs/worked_oracle.json")) {
  wref <- fromJSON("refs/worked_oracle.json", simplifyVector = FALSE); wcor <- fromJSON("corpus/worked_example.json", simplifyVector = FALSE)
  for (v in c("original", "fixed")) { f <- file.path("captured", paste0("worked_", v, ".json")); if (!file.exists(f)) next
    ch <- compare(fromJSON(f, simplifyVector = FALSE), wref, wcor, amend = TRUE)
    write.csv(ch, file.path("results", paste0("checks-worked-", v, ".csv")), row.names = FALSE)
    worked[[v]] <- list(passed = sum(ch$pass), total = nrow(ch))
    cat(sprintf("worked example (%s page): %d/%d checks (not part of the gate)\n", v, sum(ch$pass), nrow(ch))) }
}

## R-script API check: the downloaded script, without install.packages / summary, with only_priors = TRUE added to the call
api <- list()
rob_ok <- requireNamespace("RoBMA", quietly = TRUE) && as.character(packageVersion("RoBMA")) == PINS_STOCH[["RoBMA"]]
for (v in c("original", "fixed")) {
  f <- file.path("captured", paste0(v, ".json")); if (!file.exists(f)) next
  rs <- fromJSON(f, simplifyVector = FALSE)$items[["E07_builtin"]]$result$rscript
  if (is.null(rs) || !rob_ok) { cat("R-script API check (", v, "): NOT RUN\n"); api[[v]] <- NA; next }
  code <- strsplit(rs, "\n")[[1]]; code <- code[!grepl("install.packages", code, fixed = TRUE) & !grepl("^\\s*summary\\(", code)]
  code <- sub("RoBMA\\((.*)\\)", "RoBMA(\\1, only_priors = TRUE)", code)
  api_msg <- tryCatch({ suppressWarnings(suppressMessages(eval(parse(text = code), envir = new.env()))); "accepted" }, error = function(e) conditionMessage(e))
  api[[v]] <- identical(api_msg, "accepted")
  cat(sprintf("R-script API check (%s page, RoBMA 4.0.0 argument checks only): %s\n", v, if (api[[v]]) "PASS" else paste("FAIL -", api_msg)))
}
if (!isTRUE(api[[if (is.null(fixed)) "original" else "fixed"]])) status <- 1L

## planted defects on the final capture (amended comparison)
plants <- list()
if (!is.null(final)) {
  base <- fromJSON(file.path("captured", if (is.null(fixed)) "original.json" else "fixed.json"), simplifyVector = FALSE)
  okid <- names(base$items)[sapply(names(base$items), function(i) { r <- base$items[[i]]$result
    !is.null(r) && !is.null(r$last) && is.numeric(r$last$marginal$H0FE) && r$last$marginal$H0FE > 0 && is.numeric(r$last$postProb$H1RE) })][1]
  P <- list()
  P$PD1 <- base; o <- ref$datasets[[okid]]; sh <- 10 * TOL_DET * max(1, abs(o$logml$H0FE))
  P$PD1$items[[okid]]$result$last$marginal$H0FE <- base$items[[okid]]$result$last$marginal$H0FE * exp(sh)
  if (!is.null(base$items[[okid]]$result$last$logMarginal))
    P$PD1$items[[okid]]$result$last$logMarginal$H0FE <- base$items[[okid]]$result$last$logMarginal$H0FE + sh
  P$PD2 <- base; P$PD2$items[[okid]]$result$last$postProb$H1RE <- base$items[[okid]]$result$last$postProb$H1RE + 1e-5
  P$PD3 <- base; P$PD3$items[[okid]] <- NULL
  P$PD4 <- base; P$PD4$D1$normal[[5]] <- base$D1$normal[[5]] * (1 + 1e-8)          # as pre-registered (x = -1.8)
  j0 <- which.max(unlist(base$D1$normal))
  P$PD4b <- base; P$PD4b$D1$normal[[j0]] <- base$D1$normal[[j0]] * (1 + 1e-8)      # amendment A4 (largest density)
  lab <- c(PD1 = "H0FE likelihood x exp(10 x D tolerance)", PD2 = "P(H1RE) + 1e-5", PD3 = "one configuration dropped",
           PD4 = "prior density at x = -1.8 x (1 + 1e-8), as pre-registered", PD4b = "prior density at x = 0 x (1 + 1e-8), amendment A4")
  for (nm in names(P)) {
    ch <- compare(P[[nm]], ref, corpus, amend = TRUE); rej <- sum(!ch$pass) > sum(!final$pass)
    plants[[nm]] <- rej
    cat(sprintf("planted %s (%s, on %s): %s (%d failing checks)\n", nm, lab[[nm]], if (nm %in% c("PD4", "PD4b")) "D1" else okid,
                if (rej) "REJECTED" else "NOT REJECTED", sum(!ch$pass)))
    if (!rej && nm != "PD4") status <- 1L   # PD4 as pre-registered lies below the 1e-9 absolute floor (A4): reported, not gated
  }
}

## stochastic tier (RoBMA runs stored in refs/robma_runs.json by R/robma_runs.R)
stoch <- NULL
if (file.exists("refs/robma_runs.json")) {
  source("R/stochastic.R")
  stoch <- score_stochastic(fromJSON("refs/robma_runs.json", simplifyVector = FALSE), ref, corpus)
  status <- max(status, stoch$status)
} else cat("stochastic tier (RoBMA + JAGS): NOT RUN (refs/robma_runs.json absent)\n")

counts <- list(
  original_prereg = if (!is.null(orig_pre)) c(list(passed = sum(orig_pre$pass), total = nrow(orig_pre)), list(tiers = tab(orig_pre))),
  fixed_prereg = if (!is.null(fixed_pre)) c(list(passed = sum(fixed_pre$pass), total = nrow(fixed_pre)), list(tiers = tab(fixed_pre))),
  original = if (!is.null(orig)) c(list(passed = sum(orig$pass), total = nrow(orig)), list(tiers = tab(orig))),
  fixed = if (!is.null(fixed)) c(list(passed = sum(fixed$pass), total = nrow(fixed)), list(tiers = tab(fixed))),
  oracle_selfchecks = list(passed = p_self, total = n_self),
  rscript_api = api,
  planted = plants,
  stochastic = if (is.null(stoch)) "not run" else stoch$counts,
  worked_example = worked,
  descriptive_Q_at_1e9 = list(original = if (!is.null(orig)) desc9(orig), fixed = if (!is.null(fixed)) desc9(fixed),
                              Q_total = if (!is.null(final)) sum(final$tier == "Q")))
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE, null = "null"), "results/gate_counts.json")
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$gate
  same <- identical(toJSON(ex, auto_unbox = TRUE, null = "null"), toJSON(counts, auto_unbox = TRUE, null = "null"))
  cat("expected/paper_values.json gate counts:", if (same) "MATCH" else "MISMATCH", "\n")
  if (!same) status <- 1L
}
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
