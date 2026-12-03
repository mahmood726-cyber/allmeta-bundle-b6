# R reference values (refs/oracle.json) and app-independent oracle self-checks (results/oracle-selfchecks.csv).
# Every reference value is computed from bayesmeta 3.5 objects: the exact marginal posterior density of tau
# (bm$dposterior, bm$pposterior) and the exact conditional moments of mu given tau (bm$cond.moment), combined by
# R's adaptive quadrature (integrate, rel.tol 1e-12) and root finding (uniroot, tol 1e-13).
# Self-checks (gated): S1 an independent composite Gauss-Legendre rule on log(tau) with this file's own closed-form
# likelihood reproduces every integral; S2 bayesmeta's density equals likelihood x prior / normaliser; S3 Paule-Mandel
# root vs metafor; S4 bayesmeta cond.moment vs the closed-form conjugate posterior.
# bayesmeta's own DIRECT mixture summaries (default accuracy) are compared descriptively (results/oracle-direct.csv).
source("R/common.R")
suppressPackageStartupMessages({ library(jsonlite); library(bayesmeta); library(metafor) })
check_versions()
corpus <- fromJSON("corpus/corpus.json", simplifyVector = TRUE, simplifyDataFrame = FALSE)
DS <- corpus$datasets
SC <- list(); DIR <- list()
sc <- function(group, id, what, value, ref, tol) {
  dev <- abs(value - ref) / max(1, abs(ref)); ok <- is.finite(dev) && dev <= tol
  SC[[length(SC) + 1]] <<- data.frame(group = group, id = id, check = what, value = value, ref = ref, rel_dev = dev, tol = tol, pass = ok)
}
direct <- function(group, id, what, value, ref)
  DIR[[length(DIR) + 1]] <<- data.frame(group = group, id = id, quantity = what, bayesmeta_direct = value, reference = ref,
                                        rel_dev = abs(value - ref) / max(1, abs(ref)))
TOL_S1 <- 1e-8
RT <- 1e-12
qint <- function(f, br) {                     # integral over the breakpoints br (sorted; last may be Inf)
  s <- 0
  for (i in seq_len(length(br) - 1)) s <- s + integrate(f, br[i], br[i + 1], rel.tol = RT, abs.tol = 0,
                                                       subdivisions = 5000L)$value
  s
}
breaks <- function(bm, upper = Inf) {
  q <- bm$qposterior(tau.p = c(0.001, 0.05, 0.25, 0.5, 0.75, 0.95, 0.999))
  sort(unique(c(0, q[q > 0 & q < upper], upper)))
}
cm_mean <- function(bm, t) bm$cond.moment(tau = t)[, "mean"]
cm_sd   <- function(bm, t) bm$cond.moment(tau = t)[, "sd"]
post_moments <- function(bm, br, var_finite = TRUE) {
  d <- function(t) bm$dposterior(tau = t)
  m <- qint(function(t) d(t) * cm_mean(bm, t), br)
  v <- if (var_finite) qint(function(t) d(t) * (cm_sd(bm, t)^2 + cm_mean(bm, t)^2), br) - m^2 else Inf
  list(mean = m, sd = sqrt(v))
}
cdf_mu <- function(bm, br, x, predict = FALSE) qint(function(t) bm$dposterior(tau = t) *
  pnorm((x - cm_mean(bm, t)) / sqrt(cm_sd(bm, t)^2 + if (predict) t^2 else 0)), br)
qroot <- function(F, p, centre, scale) uniroot(function(x) F(x) - p, centre + c(-1, 1) * 10 * scale,
                                               extendInt = "upX", tol = 1e-13)$root

## ---- S1 machinery: composite 20-point Gauss-Legendre on u = log(tau), panels of width 0.25, u in [-30, 340] ----
GL20 <- local({ n <- 20; b <- (1:(n - 1)) / sqrt(4 * (1:(n - 1))^2 - 1); J <- matrix(0, n, n)
  J[cbind(1:(n - 1), 2:n)] <- b; J[cbind(2:n, 1:(n - 1))] <- b; e <- eigen(J, symmetric = TRUE)
  list(x = e$values, w = 2 * e$vectors[1, ]^2) })
gl_nodes <- function(a, b, h = 0.25) {
  cuts <- seq(a, b, length.out = max(2, ceiling((b - a) / h) + 1))
  m <- (head(cuts, -1) + tail(cuts, -1)) / 2; r <- diff(cuts) / 2
  list(u = as.vector(outer(GL20$x, r) + rep(m, each = 20)), w = as.vector(outer(GL20$w, r)))
}
# Posterior of tau on the nodes, from this file's own likelihood: flat mu prior (m0 = NA) or N(m0, s0^2).
s1_post <- function(y, v, logprior, upper = Inf, m0 = NA, s0 = NA, umax = 340) {
  g <- gl_nodes(-30, if (is.finite(upper)) log(upper) else umax)
  t <- exp(g$u); V <- outer(t^2, v, "+"); W <- 1 / V
  P <- rowSums(W) + if (is.na(m0)) 0 else 1 / s0^2
  m <- (as.vector(W %*% y) + if (is.na(m0)) 0 else m0 / s0^2) / P
  ll <- -0.5 * rowSums(log(2 * pi * V)) - 0.5 * rowSums(W * outer(m, y, "-")^2) + 0.5 * log(2 * pi / P) +
        if (is.na(m0)) 0 else (-0.5 * (m - m0)^2 / s0^2 - 0.5 * log(2 * pi * s0^2))
  lp <- ll + logprior(t)
  c0 <- max(lp[is.finite(lp)]); wt <- g$w * t * exp(lp - c0); wt[!is.finite(wt)] <- 0
  list(t = t, m = m, s2 = 1 / P, wt = wt, Z = sum(wt), logZ = c0 + log(sum(wt)), u = g$u)
}
s1_E <- function(p, f) sum(p$wt * f) / p$Z
s1_F <- function(p, x, predict = FALSE) s1_E(p, pnorm((x - p$m) / sqrt(p$s2 + if (predict) p$t^2 else 0)))
s1_Ftau <- function(y, v, logprior, x, m0 = NA, s0 = NA, Zfull) {   # P(tau <= x): integrate up to log(x) only
  p <- s1_post(y, v, logprior, upper = x, m0 = m0, s0 = s0); exp(p$logZ - Zfull) }

ref <- list(A = list(), B = list(), C = list())

## ---------- A: bayesian-ma (conjugate normal prior on mu, tau2 plugged in) ----------
pm_root <- function(y, v) {                   # canonical Paule-Mandel: Q(tau2) = k - 1
  k <- length(y); if (k < 2) return(0)
  Q <- function(t2) { w <- 1 / (v + t2); mu <- sum(w * y) / sum(w); sum(w * (y - mu)^2) }
  if (Q(0) <= k - 1) return(0)
  uniroot(function(t2) Q(t2) - (k - 1), c(0, 1), extendInt = "downX", tol = 1e-15)$root
}
BM_CACHE <- list()
for (cf in corpus$A) {
  d <- DS[[cf$data]]
  t2pm <- pm_root(d$y, d$vi)
  if (d$k >= 2 && cf$method == "PM" && cf$mu0 == 0 && cf$tau0 == 1) {
    fit <- rma(d$y, d$vi, method = "PM", control = list(tol = 1e-15, threshold = 1e-15, maxiter = 10000))
    sc("A", cf$id, "S3 tau2 PM: uniroot vs metafor rma(method='PM')", t2pm, fit$tau2, TOL_EXACT)
  }
  tau2 <- switch(cf$method, "0" = 0, PM = t2pm, manual = cf$tau2_manual)
  key <- paste(cf$data, cf$mu0, cf$tau0)          # cond.moment depends on data and mu prior only
  if (is.null(BM_CACHE[[key]])) BM_CACHE[[key]] <- bayesmeta(y = d$y, sigma = d$se, mu.prior.mean = cf$mu0,
                  mu.prior.sd = cf$tau0, tau.prior = function(t) dhalfnormal(t, scale = 1))
  bm <- BM_CACHE[[key]]
  cmv <- bm$cond.moment(tau = sqrt(tau2))
  m <- cmv[1, "mean"]; s <- cmv[1, "sd"]
  P <- 1 / cf$tau0^2 + sum(1 / (d$vi + tau2)); mcf <- (cf$mu0 / cf$tau0^2 + sum(d$y / (d$vi + tau2))) / P
  sc("A", cf$id, "S4 cond. mean: bayesmeta vs closed form", m, mcf, 1e-12)
  sc("A", cf$id, "S4 cond. sd: bayesmeta vs closed form", s, sqrt(1 / P), 1e-12)
  z <- qnorm(0.975)
  ref$A[[cf$id]] <- list(k = d$k, tau2PM = t2pm, tau2 = tau2, mu = m, sd = s, lo = m - z * s, hi = m + z * s,
                         pLess = pnorm((cf$threshold - m) / s),
                         pInside = pnorm((cf$rope - m) / s) - pnorm((-cf$rope - m) / s))
}
cat("A done\n")

## ---------- B: bma-tau-priors (flat prior on mu; six tau priors; model averaging) ----------
# tail = exponent a of the prior density p(tau) ~ tau^-a as tau -> Inf (Inf = lighter than any power / bounded)
lIG <- function(t) ifelse(t > 0, log(2) + log(t) + 0.1 * log(0.1) - lgamma(0.1) - 1.1 * log(t^2) - 0.1 / t^2, -Inf)
MODELS <- list(
  list(name = "halfNormal(0.5)",    d = function(t) dhalfnormal(t, scale = 0.5), tail = Inf, upper = Inf, zero = TRUE),
  list(name = "halfNormal(1.0)",    d = function(t) dhalfnormal(t, scale = 1.0), tail = Inf, upper = Inf, zero = TRUE),
  list(name = "halfCauchy(0.5)",    d = function(t) dhalfcauchy(t, scale = 0.5), tail = 2, upper = Inf, zero = TRUE),
  list(name = "halfCauchy(1.0)",    d = function(t) dhalfcauchy(t, scale = 1.0), tail = 2, upper = Inf, zero = TRUE),
  list(name = "invGamma(0.1, 0.1)", d = function(t) exp(lIG(t)), tail = 1.2, upper = Inf, zero = FALSE),
  list(name = "uniform(5)",         d = function(t) dunif(t, 0, 5), tail = Inf, upper = 5, zero = TRUE))
logLm <- function(t, y, v) sapply(t, function(tt) {   # log marginal likelihood of tau, mu integrated out (flat prior)
  V <- v + tt^2; w <- 1 / V; mh <- sum(w * y) / sum(w)
  -0.5 * sum(log(2 * pi * V)) - 0.5 * sum(w * (y - mh)^2) + 0.5 * log(2 * pi / sum(w)) })
for (cf in corpus$B) {
  d <- DS[[cf$data]]
  if (d$k < 2) { ref$B[[cf$id]] <- list(refusal = TRUE, k = d$k); next }
  per <- list(); logZ <- numeric(0); s1 <- list()
  for (M in MODELS) {
    bm <- bayesmeta(y = d$y, sigma = sqrt(d$vi), tau.prior = M$d)
    br <- breaks(bm, M$upper)
    c0 <- max(logLm(br[is.finite(br)], d$y, d$vi))
    Z <- qint(function(t) exp(logLm(t, d$y, d$vi) - c0) * M$d(t), br)
    for (tt in bm$qposterior(tau.p = c(0.1, 0.5, 0.9)))
      sc("B", cf$id, paste0("S2 ", M$name, ": dposterior vs L*prior/Z at tau=", signif(tt, 4)),
         bm$dposterior(tau = tt), exp(logLm(tt, d$y, d$vi) - c0) * M$d(tt) / Z, 1e-9)
    var_finite <- (2 - (d$k - 1) - M$tail) < -1         # E[tau^2] finite?  (PREREG 3.2)
    mom <- post_moments(bm, br, var_finite)
    if (M$zero) mode2 <- 0 else {                       # posterior mode of tau^2 (density on the tau^2 scale)
      lg <- function(x) log(bm$dposterior(tau = sqrt(x))) - log(2 * sqrt(x))
      xs <- exp(seq(log(1e-8), log(100), length.out = 4001)); j <- which.max(lg(xs))
      mode2 <- optimize(lg, c(xs[max(1, j - 1)], xs[min(length(xs), j + 1)]), maximum = TRUE, tol = 1e-14)$maximum
      lg1 <- function(x) logLm(sqrt(x), d$y, d$vi) + lIG(sqrt(x)) - log(2 * sqrt(x))
      m1 <- optimize(lg1, c(xs[max(1, j - 1)], xs[min(length(xs), j + 1)]), maximum = TRUE, tol = 1e-14)$maximum
      sc("B", cf$id, paste0("S1 ", M$name, ": tau2 mode, own density"), m1, mode2, 1e-7)   # optimiser limit ~ sqrt(eps)
    }
    lpri <- if (M$name == "invGamma(0.1, 0.1)") lIG else function(t) log(M$d(t))
    p1 <- s1_post(d$y, d$vi, lpri, upper = M$upper)
    sc("B", cf$id, paste0("S1 ", M$name, ": mean mu"), s1_E(p1, p1$m), mom$mean, TOL_S1)
    if (var_finite) sc("B", cf$id, paste0("S1 ", M$name, ": sd mu"), sqrt(s1_E(p1, p1$s2 + p1$m^2) - s1_E(p1, p1$m)^2), mom$sd, TOL_S1)
    direct("B", cf$id, paste(M$name, "mean mu"), bm$summary["mean", "mu"], mom$mean)
    if (var_finite) direct("B", cf$id, paste(M$name, "sd mu"), bm$summary["sd", "mu"], mom$sd)
    per[[M$name]] <- list(name = M$name, mu = mom$mean, sd = if (is.finite(mom$sd)) mom$sd else NULL,
                          sd_finite = is.finite(mom$sd), tau2_mode = mode2, bm = bm, br = br)
    logZ[M$name] <- c0 + log(Z); s1[[M$name]] <- p1
  }
  w <- exp(logZ - max(logZ)); w <- w / sum(w)
  lz1 <- sapply(s1, `[[`, "logZ"); w1 <- exp(lz1 - max(lz1)); w1 <- w1 / sum(w1)
  for (j in seq_along(w)) sc("B", cf$id, paste0("S1 ", names(w)[j], ": weight"), w1[j], w[j], TOL_S1)
  mu <- sum(w * sapply(per, `[[`, "mu"))
  allf <- all(sapply(per, `[[`, "sd_finite"))
  sdb <- if (allf) sqrt(sum(w * (sapply(per, function(p) p$sd)^2 + sapply(per, `[[`, "mu")^2)) - mu^2) else NULL
  Fm <- function(x) sum(sapply(seq_along(per), function(j) w[j] * cdf_mu(per[[j]]$bm, per[[j]]$br, x)))
  sc0 <- if (allf) sdb else max(sapply(per, function(p) diff(p$bm$qposterior(mu.p = c(0.25, 0.75)))))
  lo <- qroot(Fm, 0.025, mu, sc0); hi <- qroot(Fm, 0.975, mu, sc0)
  F1 <- function(x) sum(w1 * sapply(s1, function(p) s1_F(p, x)))
  sc("B", cf$id, "S1 BMA: mixture CDF at reference 2.5% point", F1(lo), 0.025, TOL_S1)
  sc("B", cf$id, "S1 BMA: mixture CDF at reference 97.5% point", F1(hi), 0.975, TOL_S1)
  ref$B[[cf$id]] <- list(refusal = FALSE, k = d$k, n_models = length(per),
    models = lapply(seq_along(per), function(j) list(name = per[[j]]$name, weight = unname(w[j]), mu = per[[j]]$mu,
      sd = per[[j]]$sd, sd_finite = per[[j]]$sd_finite, tau2_mode = per[[j]]$tau2_mode)),
    bma = list(mu = mu, sd = sdb, sd_finite = allf, lo = lo, hi = hi))
  cat("B", cf$id, "done\n")
}

## ---------- C: bayesian-mcmc (mu ~ N(0, 1000^2), tau ~ half-normal(scale)) ----------
for (cf in corpus$C) {
  d <- DS[[cf$data]]
  if (isTRUE(cf$refusal)) { ref$C[[cf$id]] <- list(refusal = TRUE, k = d$k); next }
  sc0 <- cf$tauPrior
  bm <- bayesmeta(y = d$y, sigma = d$se, mu.prior.mean = 0, mu.prior.sd = 1000,
                  tau.prior = function(t) dhalfnormal(t, scale = sc0))
  br <- breaks(bm); mom <- post_moments(bm, br)
  Fm <- function(x) cdf_mu(bm, br, x); Fp <- function(x) cdf_mu(bm, br, x, predict = TRUE)
  tq <- function(p) uniroot(function(t) bm$pposterior(tau = t) - p, c(0, max(br[is.finite(br)]) * 2),
                            extendInt = "upX", tol = 1e-13)$root
  r <- list(refusal = FALSE, k = d$k, mu_mean = mom$mean, mu_sd = mom$sd,
            mu_lo = qroot(Fm, 0.025, mom$mean, mom$sd), mu_hi = qroot(Fm, 0.975, mom$mean, mom$sd),
            tau_mean = qint(function(t) t * bm$dposterior(tau = t), br), tau_lo = tq(0.025), tau_hi = tq(0.975))
  psd <- sqrt(mom$sd^2 + qint(function(t) t^2 * bm$dposterior(tau = t), br))
  r$pred_lo <- qroot(Fp, 0.025, mom$mean, psd); r$pred_hi <- qroot(Fp, 0.975, mom$mean, psd)
  lpri <- function(t) log(dhalfnormal(t, scale = sc0))
  p1 <- s1_post(d$y, d$vi, lpri, m0 = 0, s0 = 1000)
  for (tt in bm$qposterior(tau.p = c(0.1, 0.5, 0.9))) {     # S2 with the proper mu prior
    pz <- s1_post(d$y, d$vi, lpri, upper = tt, m0 = 0, s0 = 1000)
    sc("C", cf$id, paste0("S1 P(tau <= ", signif(tt, 4), "): own rule vs bayesmeta pposterior"),
       exp(pz$logZ - p1$logZ), bm$pposterior(tau = tt), TOL_S1)
  }
  sc("C", cf$id, "S1 mean mu", s1_E(p1, p1$m), r$mu_mean, TOL_S1)
  sc("C", cf$id, "S1 sd mu", sqrt(s1_E(p1, p1$s2 + p1$m^2) - s1_E(p1, p1$m)^2), r$mu_sd, TOL_S1)
  sc("C", cf$id, "S1 mean tau", s1_E(p1, p1$t), r$tau_mean, TOL_S1)
  sc("C", cf$id, "S1 CDF mu at reference 2.5% point", s1_F(p1, r$mu_lo), 0.025, TOL_S1)
  sc("C", cf$id, "S1 CDF mu at reference 97.5% point", s1_F(p1, r$mu_hi), 0.975, TOL_S1)
  sc("C", cf$id, "S1 predictive CDF at reference 2.5% point", s1_F(p1, r$pred_lo, TRUE), 0.025, TOL_S1)
  sc("C", cf$id, "S1 predictive CDF at reference 97.5% point", s1_F(p1, r$pred_hi, TRUE), 0.975, TOL_S1)
  for (q in c("tau_lo", "tau_hi")) {
    pz <- s1_post(d$y, d$vi, lpri, upper = r[[q]], m0 = 0, s0 = 1000)
    sc("C", cf$id, paste("S1 P(tau <= reference", q, ")"), exp(pz$logZ - p1$logZ), c(tau_lo = 0.025, tau_hi = 0.975)[[q]], TOL_S1)
  }
  direct("C", cf$id, "mean mu", bm$summary["mean", "mu"], r$mu_mean)
  direct("C", cf$id, "sd mu", bm$summary["sd", "mu"], r$mu_sd)
  qm <- bm$qposterior(mu.p = c(0.025, 0.975)); qp <- bm$qposterior(theta.p = c(0.025, 0.975), predict = TRUE)
  direct("C", cf$id, "mu 2.5%", qm[1], r$mu_lo); direct("C", cf$id, "mu 97.5%", qm[2], r$mu_hi)
  direct("C", cf$id, "predictive 2.5%", qp[1], r$pred_lo); direct("C", cf$id, "predictive 97.5%", qp[2], r$pred_hi)
  direct("C", cf$id, "mean tau", bm$summary["mean", "tau"], r$tau_mean)
  ref$C[[cf$id]] <- r
  cat("C", cf$id, "done\n")
}
dir.create("refs", showWarnings = FALSE); dir.create("results", showWarnings = FALSE)
writeLines(toJSON(ref, auto_unbox = TRUE, digits = NA, pretty = TRUE, null = "null"), "refs/oracle.json")
SCd <- do.call(rbind, SC)
write.csv(SCd, "results/oracle-selfchecks.csv", row.names = FALSE)
write.csv(do.call(rbind, DIR), "results/oracle-direct.csv", row.names = FALSE)
cat(sprintf("oracle written; self-checks %d/%d (max rel dev by group: %s)\n", sum(SCd$pass), nrow(SCd),
            paste(tapply(SCd$rel_dev, SCd$group, function(x) signif(max(x), 3)), collapse = " ")))
