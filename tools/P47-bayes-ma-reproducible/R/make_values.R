# Writes results/worked_example.csv, results/failures-original.csv and expected/paper_values.json from the scored
# results (run after R/validate.R). Every number in paper_values.json names the file it comes from.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite) })
source("R/compare.R")
corpus <- fromJSON("corpus/corpus.json", simplifyVector = TRUE, simplifyDataFrame = FALSE)
ref <- fromJSON("refs/oracle.json", simplifyVector = TRUE, simplifyDataFrame = FALSE)
fx <- fromJSON("captured/fixed.json", simplifyVector = TRUE, simplifyDataFrame = FALSE)
og <- fromJSON("captured/original.json", simplifyVector = TRUE, simplifyDataFrame = FALSE)
gate <- fromJSON("results/gate_counts.json", simplifyVector = FALSE)
co <- read.csv("results/checks-original.csv"); cf <- read.csv("results/checks-fixed.csv")
self <- read.csv("results/oracle-selfchecks.csv"); dirc <- read.csv("results/oracle-direct.csv")
conv <- read.csv("results/convergence-fixed.csv")

## worked example: lin9 (Lin et al. 2021), log odds ratio steroid vs control
mc <- function(id, f) mean(vapply(fx$C[[id]], function(x) num(x[[f]]), numeric(1)))
we <- rbind(
  data.frame(page = "bayesian-ma", config = "A_lin9_P2_PM", quantity = c("tau2 (PM)", "mean", "2.5%", "97.5%"),
             app = c(num(fx$A$A_lin9_P2_PM$hook$tau2), num(fx$A$A_lin9_P2_PM$page$mu), num(fx$A$A_lin9_P2_PM$page$lo), num(fx$A$A_lin9_P2_PM$page$hi)),
             R = c(ref$A$A_lin9_P2_PM$tau2, ref$A$A_lin9_P2_PM$mu, ref$A$A_lin9_P2_PM$lo, ref$A$A_lin9_P2_PM$hi)),
  data.frame(page = "bayesian-mcmc (mean of 50 replicates)", config = "C_lin9_0.5", quantity = c("mean", "2.5%", "97.5%", "predictive 2.5%", "predictive 97.5%", "tau mean"),
             app = c(mc("C_lin9_0.5", "mu_mean"), mc("C_lin9_0.5", "mu_cri_lo"), mc("C_lin9_0.5", "mu_cri_hi"), mc("C_lin9_0.5", "pred_lo"), mc("C_lin9_0.5", "pred_hi"), mc("C_lin9_0.5", "tau_mean")),
             R = c(ref$C$C_lin9_0.5$mu_mean, ref$C$C_lin9_0.5$mu_lo, ref$C$C_lin9_0.5$mu_hi, ref$C$C_lin9_0.5$pred_lo, ref$C$C_lin9_0.5$pred_hi, ref$C$C_lin9_0.5$tau_mean)),
  data.frame(page = "bma-tau-priors (corrected)", config = "B_lin9", quantity = c("mean", "2.5%", "97.5%"),
             app = c(num(fx$B$B_lin9$muHat), num(fx$B$B_lin9$ci_lo), num(fx$B$B_lin9$ci_hi)),
             R = c(ref$B$B_lin9$bma$mu, ref$B$B_lin9$bma$lo, ref$B$B_lin9$bma$hi)),
  data.frame(page = "bma-tau-priors (original)", config = "B_lin9", quantity = c("mean", "2.5%", "97.5%"),
             app = c(num(og$B$B_lin9$muHat), num(og$B$B_lin9$ci_lo), num(og$B$B_lin9$ci_hi)),
             R = c(ref$B$B_lin9$bma$mu, ref$B$B_lin9$bma$lo, ref$B$B_lin9$bma$hi)))
we$OR_app <- exp(we$app); we$OR_R <- exp(we$R)
we$OR_app[grepl("tau", we$quantity)] <- NA; we$OR_R[grepl("tau", we$quantity)] <- NA
write.csv(we, "results/worked_example.csv", row.names = FALSE)

## original-page failures by quantity class
f <- co[!co$pass, ]
f$class <- sapply(strsplit(f$quantity, ") ", fixed = TRUE), function(x) x[length(x)])
f$failed <- 1L
fa <- aggregate(failed ~ app + class, data = f, FUN = sum)
fa$max_rel_dev <- as.numeric(tapply(f$abs_dev / pmax(1, abs(f$ref)), paste(f$app, f$class), max)[paste(fa$app, fa$class)])
write.csv(fa, "results/failures-original.csv", row.names = FALSE)

per_app <- function(ch) setNames(lapply(split(ch$pass, ch$app), function(p) list(passed = sum(p), total = length(p))), sort(unique(ch$app)))
mcz <- cf[cf$type == "monte-carlo", ]; mcz$z <- (mcz$value - mcz$ref) / mcz$mcse
V <- function(value, source) list(value = value, source = source)
pv <- list(
  gate = gate,
  commits = list(allmeta_original = "72fe82d31b63b7ff3b2a1c8f32d864ae59d9e3d1",
                 allmeta_fixed = sub("^# allmeta commit ", "", readLines("app/fixed/SOURCE_SHA256", 1)),
                 fix_branch = "f1000/p47-bayesma (local, not pushed)"),
  versions = as.list(PINS),
  corpus = list(datasets = length(corpus$datasets), A = length(corpus$A), B = length(corpus$B), C = length(corpus$C),
                mcmc_replicates = MC_REPS),
  values = list(
    original_by_page = V(per_app(co), "results/checks-original.csv"),
    fixed_by_page = V(per_app(cf), "results/checks-fixed.csv"),
    mc_checks = V(mc_count(corpus), "R/compare.R mc_count (corpus/corpus.json)"),
    mc_multiplier = V(round(mc_mult(corpus), 4), "R/compare.R mc_mult"),
    mc_max_abs_z_fixed = V(round(max(abs(mcz$z)), 3), "results/checks-fixed.csv (monte-carlo rows, (value-ref)/mcse)"),
    oracle_selfchecks_max_rel_dev = V(as.list(signif(tapply(self$rel_dev, self$group, max), 3)), "results/oracle-selfchecks.csv"),
    bayesmeta_direct_vs_reference_max_rel_dev = V(signif(max(dirc$rel_dev), 3), "results/oracle-direct.csv"),
    bayesmeta_direct_vs_reference_median_rel_dev = V(signif(median(dirc$rel_dev), 3), "results/oracle-direct.csv"),
    mcmc_replicates_labelled_converged = V(list(converged = sum(conv$converged), total = sum(conv$reps)), "results/convergence-fixed.csv"),
    mcmc_configs_with_majority_not_converged = V(conv$id[conv$converged < conv$reps / 2], "results/convergence-fixed.csv"),
    original_failures_by_class = V(fa, "results/failures-original.csv"),
    worked_example = V(we, "results/worked_example.csv")))
dir.create("expected", showWarnings = FALSE)
writeLines(toJSON(pv, auto_unbox = TRUE, pretty = TRUE, digits = NA), "expected/paper_values.json")
cat("expected/paper_values.json written\n")
