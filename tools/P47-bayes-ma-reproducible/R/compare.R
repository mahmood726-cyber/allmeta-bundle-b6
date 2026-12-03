# Scores one capture against refs/oracle.json. Returns one row per check (PREREG sections 3-5).
num <- function(x) {
  if (is.null(x)) return(NA_real_)
  if (is.character(x)) return(switch(x, "Infinity" = Inf, "-Infinity" = -Inf, "NaN" = NaN, suppressWarnings(as.numeric(x))))
  as.numeric(x)
}
# number of Monte Carlo checks in the pre-registered corpus, and the resulting bound multiplier
mc_count <- function(corpus) 9L * sum(!vapply(corpus$C, function(cf) isTRUE(cf$refusal), logical(1)))
mc_mult <- function(corpus) qt(1 - MC_ALPHA / (2 * mc_count(corpus)), MC_REPS - 1L)

compare <- function(cap, ref, corpus) {
  rows <- list()
  add <- function(app, id, q, value, R, type, bound, pass, extra = NA_real_)
    rows[[length(rows) + 1]] <<- data.frame(app = app, id = id, quantity = q, value = value, ref = R, type = type,
                                            abs_dev = abs(value - R), bound = bound, pass = isTRUE(pass), mcse = extra)
  near <- function(app, id, q, v, R, tol) {
    v <- num(v); b <- tol * max(1, abs(R))
    add(app, id, q, v, R, if (tol == TOL_EXACT) "exact-1e-9" else "quad-1e-6", b, is.finite(v) && abs(v - R) <= b)
  }
  ## A: bayesian-ma
  for (cf in corpus$A) {
    r <- ref$A[[cf$id]]; c <- cap$A[[cf$id]]
    pg <- if (is.null(c)) NULL else c$page; hk <- if (is.null(c)) NULL else c$hook
    add("bayesian-ma", cf$id, "page k", num(pg$k), r$k, "exact", 0, !is.null(pg) && identical(num(pg$k), as.numeric(r$k)))
    for (q in c("mu", "lo", "hi")) near("bayesian-ma", cf$id, paste("page", q), pg[[q]], r[[q]], TOL_EXACT)
    for (q in c("tau2PM", "tau2", "mu", "sd", "lo", "hi", "pLess", "pInside"))
      near("bayesian-ma", cf$id, paste("hook", q), hk[[q]], r[[q]], TOL_EXACT)
  }
  ## B: bma-tau-priors
  for (cf in corpus$B) {
    r <- ref$B[[cf$id]]; c <- cap$B[[cf$id]]
    if (isTRUE(r$refusal)) { add("bma-tau-priors", cf$id, "refuses k < 2", NA, NA, "exact", 0, !is.null(c) && isTRUE(c$refusal)); next }
    ok <- !is.null(c) && !isTRUE(c$refusal)
    add("bma-tau-priors", cf$id, "number of models", if (ok) length(c$perModel) else NA, r$n_models, "exact", 0,
        ok && length(c$perModel) == r$n_models)
    sdq <- function(q, v, Rsd, finite) {
      if (finite) near("bma-tau-priors", cf$id, q, v, Rsd, TOL_QUAD)
      else add("bma-tau-priors", cf$id, paste(q, "(R: infinite)"), num(v), Inf, "non-finite expected", 0,
               ok && !is.finite(num(v)))
    }
    for (m in r$models) {
      am <- if (ok) Filter(function(x) identical(x$name, m$name), c$perModel) else list()
      am <- if (length(am)) am[[1]] else NULL
      near("bma-tau-priors", cf$id, paste(m$name, "weight"), am$weight, m$weight, TOL_QUAD)
      near("bma-tau-priors", cf$id, paste(m$name, "mean mu"), am$muHat, m$mu, TOL_QUAD)
      sdq(paste(m$name, "sd mu"), am$sePost, num(m$sd), isTRUE(m$sd_finite))
      near("bma-tau-priors", cf$id, paste(m$name, "tau2 mode"), am$tau2_mode, m$tau2_mode, TOL_QUAD)
    }
    near("bma-tau-priors", cf$id, "BMA mean mu", if (ok) c$muHat, r$bma$mu, TOL_QUAD)
    sdq("BMA sd mu", if (ok) c$sePost, num(r$bma$sd), isTRUE(r$bma$sd_finite))
    near("bma-tau-priors", cf$id, "BMA 95% CrI lower", if (ok) c$ci_lo, r$bma$lo, TOL_QUAD)
    near("bma-tau-priors", cf$id, "BMA 95% CrI upper", if (ok) c$ci_hi, r$bma$hi, TOL_QUAD)
  }
  ## C: bayesian-mcmc
  cmult <- mc_mult(corpus)
  for (cf in corpus$C) {
    r <- ref$C[[cf$id]]; c <- cap$C[[cf$id]]
    if (isTRUE(r$refusal)) {
      add("bayesian-mcmc", cf$id, "refuses k < 3", NA, NA, "exact", 0,
          length(c) > 0 && all(vapply(c, function(x) isTRUE(x$refusal), logical(1)))); next }
    reps <- if (is.null(c)) list() else Filter(function(x) !isTRUE(x$refusal), c)
    add("bayesian-mcmc", cf$id, "k on every replicate", length(reps), MC_REPS, "exact", 0,
        length(reps) == MC_REPS && all(vapply(reps, function(x) identical(num(x$k), as.numeric(r$k)), logical(1))))
    for (q in c("mu_mean", "mu_sd", "mu_lo", "mu_hi", "tau_mean", "tau_lo", "tau_hi", "pred_lo", "pred_hi")) {
      fld <- c(mu_lo = "mu_cri_lo", mu_hi = "mu_cri_hi", tau_lo = "tau_cri_lo", tau_hi = "tau_cri_hi")
      f <- if (q %in% names(fld)) fld[[q]] else q
      v <- vapply(reps, function(x) num(x[[f]]), numeric(1))
      R <- r[[q]]
      if (length(v) < 2 || any(!is.finite(v))) { add("bayesian-mcmc", cf$id, q, NA, R, "monte-carlo", NA, FALSE); next }
      mcse <- sd(v) / sqrt(length(v)); b <- cmult * mcse + TOL_QUAD * max(1, abs(R))
      add("bayesian-mcmc", cf$id, q, mean(v), R, "monte-carlo", b, length(v) == MC_REPS && abs(mean(v) - R) <= b, mcse)
    }
  }
  do.call(rbind, rows)
}

# Descriptive only (not gated): share of replicates the page labels converged (R-hat <= 1.01, ESS >= 400).
convergence <- function(cap, corpus) {
  out <- list()
  for (cf in corpus$C) {
    if (isTRUE(cf$refusal)) next
    reps <- Filter(function(x) !isTRUE(x$refusal), cap$C[[cf$id]])
    g <- function(f) vapply(reps, function(x) num(x[[f]]), numeric(1))
    out[[length(out) + 1]] <- data.frame(id = cf$id, reps = length(reps),
      converged = sum(vapply(reps, function(x) isTRUE(x$converged), logical(1))),
      rhat_mu_max = max(g("rhat_mu")), rhat_tau_max = max(g("rhat_tau")),
      ess_mu_min = min(g("ess_mu")), ess_tau_min = min(g("ess_tau")))
  }
  do.call(rbind, out)
}
