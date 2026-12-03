# Deterministic R reference for the page's four-model ensemble (PREREG section 3).
# Priors (as stated by the page): mu ~ N(0, 1); tau ~ Half-Normal(0, 1); models H0FE, H1FE, H0RE, H1RE, prior 1/4 each.
# Everything is computed on the log scale. Writes refs/oracle.json and results/oracle-selfchecks.csv.
# The metaBMA cross-check (loads rstan, > 300 MB) is in R/oracle_metabma.R.
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(BayesTools) })
check_versions()
corpus <- fromJSON("corpus/corpus.json", simplifyVector = FALSE)
S0 <- 1     # prior SD of mu
TAUSD <- 1  # prior scale of tau
l0 <- function(y, v, t2) sum(dnorm(y, 0, sqrt(v + t2), log = TRUE))
# log of int prod N(y_i; mu, v_i + t2) N(mu; 0, S0^2) dmu (closed form) and the conditional posterior mean of mu
lC <- function(y, v, t2) { w <- 1 / (v + t2); A <- sum(w) + 1 / S0^2; B <- sum(w * y)
  c(l = sum(dnorm(y, 0, sqrt(v + t2), log = TRUE)) - 0.5 * log(S0^2 * A) + B^2 / (2 * A), m = B / A) }
lprior_tau <- function(tau) log(2) + dnorm(tau, 0, TAUSD, log = TRUE)
# log of the integral over tau in [0, Inf) of exp(g(tau)); split at the mode and shifted by the maximum
int_tau <- function(g, rel = 1e-12) {
  gv <- Vectorize(g)
  grid <- c(0, 10^seq(-6, 2, length.out = 4001))
  gg <- gv(grid)
  if (all(!is.finite(gg))) return(-Inf)
  j <- which.max(gg); M <- gg[j]; md <- grid[j]
  if (j > 1 && j < length(grid)) {
    o <- optimize(gv, c(grid[j - 1], grid[j + 1]), maximum = TRUE, tol = 1e-12)
    if (o$objective > M) { M <- o$objective; md <- o$maximum }
  }
  f <- function(t) exp(gv(t) - M)
  a <- if (md > 0) integrate(f, 0, md, rel.tol = rel, abs.tol = 0, subdivisions = 2000L)$value else 0
  b <- integrate(f, md, Inf, rel.tol = rel, abs.tol = 0, subdivisions = 2000L)$value
  M + log(a + b)
}
oracle_one <- function(y, se) {
  v <- se^2
  lH0FE <- l0(y, v, 0)
  c1 <- lC(y, v, 0); lH1FE <- c1[["l"]]; mH1FE <- c1[["m"]]
  lH0RE <- int_tau(function(t) l0(y, v, t^2) + lprior_tau(t))
  lH1RE <- int_tau(function(t) lC(y, v, t^2)[["l"]] + lprior_tau(t))
  # E[mu | H1RE] = int m(tau) w(tau) dtau / int w(tau) dtau; m(tau) may change sign -> positive and negative parts
  lpos <- int_tau(function(t) { z <- lC(y, v, t^2); z[["l"]] + lprior_tau(t) + log(max(z[["m"]], 0)) })
  lneg <- int_tau(function(t) { z <- lC(y, v, t^2); z[["l"]] + lprior_tau(t) + log(max(-z[["m"]], 0)) })
  mH1RE <- (if (is.finite(lpos)) exp(lpos - lH1RE) else 0) - (if (is.finite(lneg)) exp(lneg - lH1RE) else 0)
  lml <- c(H0FE = lH0FE, H1FE = lH1FE, H0RE = lH0RE, H1RE = lH1RE)
  lp <- lml + log(0.25); lZ <- lse(lp); post <- exp(lp - lZ)
  logBFe <- lse(lml[c("H1FE", "H1RE")]) - lse(lml[c("H0FE", "H0RE")])
  logBFh <- lse(lml[c("H0RE", "H1RE")]) - lse(lml[c("H0FE", "H1FE")])
  list(k = length(y), logml = as.list(lml), post = as.list(post), logBFe = unname(logBFe), logBFh = unname(logBFh),
       pInclEffect = post[["H1FE"]] + post[["H1RE"]], pInclHetero = post[["H0RE"]] + post[["H1RE"]],
       muH1FE = mH1FE, muH1RE = mH1RE, muMA = post[["H1FE"]] * mH1FE + post[["H1RE"]] * mH1RE)
}
## ---- self-checks (app-independent; PREREG section 3.3) ----
self <- list()
addself <- function(id, q, a, b, tol) self[[length(self) + 1]] <<- data.frame(dataset = id, check = q, value = a, alt = b,
  absdiff = abs(a - b), tol = tol * max(1, abs(b)), pass = isTRUE(is.finite(a) && is.finite(b) && abs(a - b) <= tol * max(1, abs(b))))
alt_H1FE <- function(y, v, m) {
  g <- function(mu) sapply(mu, function(u) sum(dnorm(y, u, sqrt(v), log = TRUE)) + dnorm(u, 0, S0, log = TRUE))
  M <- g(m); f <- function(mu) exp(g(mu) - M)
  M + log(integrate(f, -Inf, m, rel.tol = 1e-12, abs.tol = 0, subdivisions = 2000L)$value +
          integrate(f, m, Inf, rel.tol = 1e-12, abs.tol = 0, subdivisions = 2000L)$value)
}
alt_H0RE <- function(y, v) {  # substitution tau = u / (1 - u), u in (0, 1)
  g <- function(u) { t <- u / (1 - u); l0(y, v, t^2) + lprior_tau(t) - 2 * log(1 - u) }
  gv <- Vectorize(g); uu <- seq(1e-6, 1 - 1e-6, length.out = 4001); gu <- gv(uu); M <- max(gu); md <- uu[which.max(gu)]
  f <- function(u) exp(gv(u) - M)
  M + log(integrate(f, 0, md, rel.tol = 1e-12, abs.tol = 0, subdivisions = 2000L)$value +
          integrate(f, md, 1, rel.tol = 1e-12, abs.tol = 0, subdivisions = 2000L)$value)
}
alt_H1RE <- function(y, v, lref) {  # nested two-dimensional integration, no closed form for mu
  inner <- function(t) {
    cm <- lC(y, v, t^2)[["m"]]
    g <- function(mu) sapply(mu, function(u) sum(dnorm(y, u, sqrt(v + t^2), log = TRUE)) + dnorm(u, 0, S0, log = TRUE)) + lprior_tau(t) - lref
    f <- function(mu) exp(g(mu))
    integrate(f, -Inf, cm, rel.tol = 1e-11, abs.tol = 0, subdivisions = 2000L)$value +
      integrate(f, cm, Inf, rel.tol = 1e-11, abs.tol = 0, subdivisions = 2000L)$value
  }
  fi <- Vectorize(inner)
  lref + log(integrate(fi, 0, Inf, rel.tol = 1e-10, abs.tol = 0, subdivisions = 2000L)$value)
}
ref <- list()
for (d in corpus$datasets) {
  y <- unlist(d$yi); se <- unlist(d$sei); v <- se^2
  o <- oracle_one(y, se); ref[[d$id]] <- o
  addself(d$id, "logml_H1FE closed form vs integrate over mu", o$logml$H1FE, alt_H1FE(y, v, o$muH1FE), TOL_DET)
  addself(d$id, "logml_H0RE tau vs u = tau/(1+tau)", o$logml$H0RE, alt_H0RE(y, v), TOL_DET)
  addself(d$id, "logml_H1RE 1-D (closed mu) vs nested 2-D", o$logml$H1RE, alt_H1RE(y, v, o$logml$H1RE), 1e-8)
  addself(d$id, "post probs sum to 1", sum(unlist(o$post)), 1, 1e-12)
}
refp <- list()   # parse probes: reference on the rows the page's documented parse rule keeps
for (p in corpus$probes) if (!is.null(p$yi)) refp[[p$id]] <- oracle_one(unlist(p$yi), unlist(p$sei))
# prior densities: BayesTools 0.3.0 vs closed form, on the D1 grid
grid <- seq(-3, 3, by = 0.3); gpos <- seq(0.05, 6.05, by = 0.3)
pN <- BayesTools::prior("normal", list(0, 1)); pH <- BayesTools::prior("normal", list(0, 1), truncation = list(0, Inf))
dN <- BayesTools::pdf(pN, grid); dH <- BayesTools::pdf(pH, gpos)
for (j in seq_along(grid)) addself("D1", sprintf("BayesTools normal pdf at %.2f vs dnorm", grid[j]), dN[j], dnorm(grid[j]), 1e-12)
for (j in seq_along(gpos)) addself("D1", sprintf("BayesTools half-normal pdf at %.2f vs 2 dnorm", gpos[j]), dH[j], 2 * dnorm(gpos[j]), 1e-12)
# reference integrals for the page's exported quadrature routine (D3); the integrands are defined in harness/run_app.cjs
D3 <- list(
  D3a = list(f = "normal pdf on [-9, 9]", value = pnorm(9) - pnorm(-9)),
  D3b = list(f = "2 x normal pdf on [0, 10]", value = 2 * (pnorm(10) - 0.5)),
  D3c = list(f = "x times normal pdf on [-9, 9]", value = 0),
  D3d = list(f = "normal pdf (mean 0.3, sd 0.01) on [-9, 9]", value = pnorm(9, 0.3, 0.01) - pnorm(-9, 0.3, 0.01)),
  D3e = list(f = "exp(x) on [0, 1]", value = exp(1) - 1))
selft <- do.call(rbind, self)
dir.create("refs", showWarnings = FALSE); dir.create("results", showWarnings = FALSE)
writeLines(toJSON(list(datasets = ref, probes = refp, D1 = list(grid = grid, normal = dN, gpos = gpos, halfnormal = dH), D3 = D3,
  meta = list(R = R.version.string, BayesTools = as.character(packageVersion("BayesTools")))),
  auto_unbox = TRUE, pretty = TRUE, digits = NA), "refs/oracle.json")
write.csv(selft, "results/oracle-selfchecks.csv", row.names = FALSE)
if (file.exists("corpus/worked_example.json")) {   # worked example reference (reported separately from the gate)
  wc <- fromJSON("corpus/worked_example.json", simplifyVector = FALSE)
  wref <- lapply(wc$datasets, function(d) oracle_one(unlist(d$yi), unlist(d$sei))); names(wref) <- sapply(wc$datasets, `[[`, "id")
  writeLines(toJSON(list(datasets = wref, probes = list(), D1 = list(grid = list(), normal = list(), gpos = list(), halfnormal = list()), D3 = setNames(list(), character(0))),
    auto_unbox = TRUE, pretty = TRUE, digits = NA), "refs/worked_oracle.json")
}
cat(sprintf("oracle: %d datasets; self-checks %d/%d\n", length(ref), sum(selft$pass), nrow(selft)))
