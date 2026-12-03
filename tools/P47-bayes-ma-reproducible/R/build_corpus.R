# Builds corpus/corpus.json (datasets + configurations of the three pages). No app output is used.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(metafor) })
check_versions()
ds <- list()
add <- function(id, y, se, note) ds[[id]] <<- list(id = id, y = I(y), se = I(se), vi = I(se^2), k = length(y), note = note)
add("k1",  0.30, 0.10, "single study")
add("k2",  c(0.10, 0.60), c(0.15, 0.20), "two heterogeneous studies")
add("k2h", c(0.20, 0.25), c(0.15, 0.20), "two homogeneous studies (Q < k-1, PM tau2 = 0)")
add("k3",  c(0.05, 0.40, 0.25), c(0.12, 0.18, 0.10), "three studies")
add("k5",  c(0.42, 0.18, 0.55, 0.30, 0.12), c(0.10, 0.14, 0.20, 0.09, 0.07), "bayesian-ma test fixture data")
add("k5z", rep(0.20, 5), c(0.10, 0.15, 0.20, 0.12, 0.08), "tau2 = 0 edge: identical estimates (Q = 0)")
add("k6",  c(0.30, 0.10, 0.45, 0.22, 0.55, 0.05), c(0.10, 0.12, 0.15, 0.09, 0.20, 0.08), "bayesian-mcmc test fixture data")
add("k10", c(0.12, 0.35, -0.05, 0.28, 0.50, 0.18, 0.07, 0.41, 0.22, 0.30),
           c(0.10, 0.15, 0.12, 0.20, 0.25, 0.09, 0.11, 0.18, 0.14, 0.16), "ten studies")
add("k4s", c(1.2, 2.5, 0.4, 1.9), c(0.5, 0.6, 0.4, 0.7), "four studies, large between-study spread")
lin <- read.csv("corpus/worked_example_lin2021.csv", stringsAsFactors = FALSE)
es <- escalc(measure = "OR", ai = events_steroid, n1i = total_steroid, ci = events_control, n2i = total_control,
             data = lin, add = 0.5, to = "only0")
ds[["lin9"]] <- list(id = "lin9", y = as.numeric(es$yi), se = sqrt(as.numeric(es$vi)), vi = as.numeric(es$vi), k = nrow(lin),
                     note = "Lin et al. 2021 Crit Care 25:122 (CC BY 4.0), hospital mortality, log odds ratio steroid vs control; 0.5 added to the cells of the one trial with a zero cell",
                     labels = lin$study)
A <- list(); B <- list(); C <- list()
priors <- list(P1 = c(0, 1), P2 = c(0, 100), P3 = c(0.3, 0.2))
for (d in names(ds)) for (p in names(priors)) for (m in c("0", "PM", "manual")) {
  thr <- if (p == "P3") 0.2 else 0; rope <- if (p == "P3") 0.05 else 0.1
  A[[length(A) + 1]] <- list(id = paste("A", d, p, m, sep = "_"), data = d, mu0 = priors[[p]][1], tau0 = priors[[p]][2],
                             method = m, tau2_manual = if (m == "manual") 0.04 else 0, threshold = thr, rope = rope)
}
for (d in names(ds)) B[[length(B) + 1]] <- list(id = paste("B", d, sep = "_"), data = d)
for (d in names(ds)) {
  if (ds[[d]]$k < 3) { C[[length(C) + 1]] <- list(id = paste("C", d, "refusal", sep = "_"), data = d, tauPrior = 1, refusal = TRUE); next }
  for (tp in c(0.5, 1, 2)) C[[length(C) + 1]] <- list(id = paste("C", d, tp, sep = "_"), data = d, tauPrior = tp, refusal = FALSE)
}
# MCMC settings = the page defaults; replicate r uses clock value (Date.now) 1000003 * r
corpus <- list(datasets = ds, A = A, B = B, C = C,
               mcmc = list(iter = 10000L, burn = 2000L, chains = 2L, reps = MC_REPS, clock = 1000003L * seq_len(MC_REPS)))
writeLines(toJSON(corpus, auto_unbox = TRUE, digits = NA, pretty = TRUE), "corpus/corpus.json")
cat(sprintf("corpus: %d datasets, A %d, B %d, C %d configurations\n", length(ds), length(A), length(B), length(C)))
