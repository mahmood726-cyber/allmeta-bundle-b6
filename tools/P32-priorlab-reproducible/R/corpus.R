# corpus.R — builds the pre-registered corpus (PREREG.md sections A–G) and the SHELF 1.13.0 reference values.
# Usage: Rscript --no-environ R/corpus.R <outdir> [<R library>]    (writes corpus.json and reference.json)
# Fail-closed: stops unless R 4.6.x and SHELF 1.13.0 are loaded.
args <- commandArgs(TRUE)
outdir <- if (length(args)) args[1] else "data"
lib <- if (length(args) > 1) args[2] else Sys.getenv("PRIORLAB_RLIB", "")
if (nzchar(lib)) .libPaths(c(lib, .libPaths()))
suppressPackageStartupMessages({ library(SHELF); library(jsonlite) })
stopifnot(R.version$major == "4", startsWith(R.version$minor, "6"))
if (as.character(packageVersion("SHELF")) != "1.13.0") stop("SHELF 1.13.0 required, found ", packageVersion("SHELF"))
dir.create(outdir, showWarnings = FALSE, recursive = TRUE)
# SHELF internals used by feedback(), plinearpool(), qlinearpool() and plotfit()
expertquantiles <- SHELF:::expertquantiles
expertprobs <- SHELF:::expertprobs
expertdensity <- SHELF:::expertdensity

FAM <- c("normal", "t", "gamma", "lognormal", "logt", "beta", "mirrorgamma", "mirrorlognormal", "mirrorlogt")
SLOT <- c(normal = "Normal", t = "Student.t", gamma = "Gamma", lognormal = "Log.normal", logt = "Log.Student.t",
          beta = "Beta", mirrorgamma = "mirrorgamma", mirrorlognormal = "mirrorlognormal", mirrorlogt = "mirrorlogt")
FQ <- c(0.01, 0.05, 0.1, 0.25, 0.5, 0.75, 0.9, 0.95, 0.99)
TDF <- 3
fin <- function(x) if (is.finite(x)) x else NULL          # JSON: infinite limits -> null
num <- function(x) if (length(x) == 0 || is.na(x)) NULL else if (is.infinite(x)) (if (x > 0) "Inf" else "-Inf") else x
numv <- function(v) lapply(v, num)

# ---------- reference for one expert inside a fit object ----------
fam_ref <- function(fit, ex, fv) {
  out <- list()
  for (f in FAM) {
    s <- fit$ssq[ex, f]
    if (is.na(s)) { out[[f]] <- list(fitted = FALSE); next }
    par <- as.numeric(fit[[SLOT[f]]][ex, ])
    if (f %in% c("t", "logt", "mirrorlogt")) par <- par[1:2]
    qv <- expertquantiles(fit, FQ, d = f, ex = ex)
    pv <- expertprobs(fit, fv, d = f, ex = ex)
    dv <- sapply(fv, function(x) expertdensity(fit, d = f, ex = ex, pl = x, pu = x, nx = 1)$fx[1])
    out[[f]] <- list(fitted = TRUE, params = par, ssq = s, q = numv(qv), p = numv(pv), d = numv(dv))
  }
  out
}
best9 <- function(fit, ex) {
  s <- unlist(fit$ssq[ex, FAM]); s <- s[!is.na(s)]
  if (!length(s)) return(list(best = NULL, tie = FALSE))
  o <- sort(s); tie <- length(o) > 1 && (o[2] - o[1]) <= 1e-12
  list(best = names(s)[which.min(s)], alt = if (tie) names(o)[2] else NULL, tie = tie)
}
feedback_values <- function(vals, lower, upper, fit, ex) {
  e <- c(qnorm(0.02, fit$Normal[ex, 1], fit$Normal[ex, 2]), qnorm(0.98, fit$Normal[ex, 1], fit$Normal[ex, 2]))
  e <- pmin(pmax(e, lower), upper)
  c(vals, e)
}
run_single <- function(id, vals, probs, lower, upper, group, meta = list()) {
  cfg <- list(id = id, kind = "single", group = group, vals = vals, probs = probs, lower = fin(lower), upper = fin(upper),
              tdf = TDF, fq = FQ, meta = meta)
  res <- tryCatch(fitdist(vals, probs, lower = lower, upper = upper, tdf = TDF), error = function(e) e)
  if (inherits(res, "error")) return(list(cfg = cfg, ref = list(id = id, refused = TRUE, reason = conditionMessage(res))))
  if (is.na(res$ssq[1, "normal"])) {
    return(list(cfg = cfg, ref = list(id = id, refused = TRUE, reason = "exponential fallback (no probability < 0.4 and > 0.6)")))
  }
  fv <- feedback_values(vals, lower, upper, res, 1)
  cfg$fv <- fv
  fb <- SHELF:::feedbacksingle(res, quantiles = FQ, values = fv, sf = 3)
  rq <- lapply(FAM, function(f) if (f %in% names(fb$fitted.quantiles)) numv(fb$fitted.quantiles[[f]]) else NULL); names(rq) <- FAM
  rp <- lapply(FAM, function(f) if (f %in% names(fb$fitted.probabilities)) numv(fb$fitted.probabilities[[f]]) else NULL); names(rp) <- FAM
  b <- best9(res, 1)
  # R density at 9 points for the export check: equally spaced between the best fit's 5% and 95% quantiles
  bq <- expertquantiles(res, c(0.05, 0.95), d = b$best, ex = 1)
  xe <- seq(bq[1], bq[2], length.out = 9)
  cfg$xexport <- xe
  list(cfg = cfg, ref = list(id = id, refused = FALSE, families = fam_ref(res, 1, fv), best = b$best, best_alt = b$alt,
                             tie = b$tie, fb_sf3_q = rq, fb_sf3_p = rp))
}

configs <- list(); refs <- list()
add <- function(r) { configs[[length(configs) + 1]] <<- r$cfg; refs[[length(refs) + 1]] <<- r$ref }

# ---------- B. grid ----------
GEN <- list(
  list(n = "N01",   cls = "real", q = function(p) qnorm(p, 0, 1),        L2 = c(-8, 8)),
  list(n = "N10",   cls = "real", q = function(p) qnorm(p, 10, 3),       L2 = c(10 - 24, 10 + 24)),
  list(n = "t3",    cls = "real", q = function(p) 2 + 0.5 * qt(p, 3),    L2 = c(2 - 20, 2 + 20)),
  list(n = "G2",    cls = "pos",  q = function(p) qgamma(p, 2, 0.5),     L2 = c(0, 3 * qgamma(0.999, 2, 0.5))),
  list(n = "G9",    cls = "pos",  q = function(p) qgamma(p, 9, 3),       L2 = c(0, 3 * qgamma(0.999, 9, 3))),
  list(n = "LN1",   cls = "pos",  q = function(p) qlnorm(p, 1, 0.5),     L2 = c(0, 3 * qlnorm(0.999, 1, 0.5))),
  list(n = "LN0",   cls = "pos",  q = function(p) qlnorm(p, 0, 1),       L2 = c(0, 3 * qlnorm(0.999, 0, 1))),
  list(n = "B25",   cls = "unit", q = function(p) qbeta(p, 2, 5),        L2 = c(0, Inf)),
  list(n = "B3070", cls = "unit", q = function(p) qbeta(p, 30, 70),      L2 = c(0, Inf)),
  list(n = "B0808", cls = "unit", q = function(p) qbeta(p, 0.8, 0.8),    L2 = c(0, Inf)))
L1 <- list(real = c(-Inf, Inf), pos = c(0, Inf), unit = c(0, 1))
SCH <- list(S1 = c(.25, .5, .75), S2 = c(.05, .25, .5, .75, .95), S3 = c(.1, .5, .9), S4 = c(.05, .33, .5, .66, .95))
excluded <- list()
gridcells <- list()
for (sn in names(SCH)) for (ln in c("L1", "L2")) for (vn in c("exact", "round2")) {
  cell <- paste(sn, ln, vn, sep = "_")
  for (g in GEN) {
    p <- SCH[[sn]]; v <- g$q(p)
    if (vn == "round2") v <- signif(v, 2)
    lim <- if (ln == "L1") L1[[g$cls]] else g$L2
    id <- paste("B", cell, g$n, sep = "_")
    if (any(diff(v) <= 0)) { excluded[[length(excluded) + 1]] <- list(id = id, reason = "rounded values not strictly increasing"); next }
    add(run_single(id, v, p, lim[1], lim[2], "B", list(cell = cell, gen = g$n, cls = g$cls)))
    gridcells[[cell]][[g$n]] <- list(vals = v, probs = p, lower = lim[1], upper = lim[2])
  }
}

# ---------- A. SHELF examples + page examples (single-expert parts) ----------
add(run_single("A1", c(20, 30, 50), c(.25, .5, .75), 0, Inf, "A"))
add(run_single("A2_e1", c(20, 30, 50), c(.25, .5, .75), 0, Inf, "A"))
add(run_single("A2_e2", c(55, 60, 70), c(.25, .5, .75), 0, Inf, "A"))
add(run_single("A3_e1", c(50, 60, 65), c(.25, .5, .75), 10, 100, "A"))
add(run_single("A3_e2", c(40, 50, 60), c(.33, .5, .66), 0, Inf, "A"))
add(run_single("A4_e1", c(30, 40, 50), c(.25, .5, .75), 0, 100, "A"))
add(run_single("A4_e2", c(20, 25, 35), c(.25, .5, .75), 0, 100, "A"))
P5 <- c(.05, .25, .5, .75, .95)
add(run_single("A5_te_E1", c(-0.8, -0.4, -0.2, 0.0, 0.3), P5, -Inf, Inf, "A"))
add(run_single("A5_te_E2", c(-0.6, -0.3, -0.15, 0.05, 0.4), P5, -Inf, Inf, "A"))
add(run_single("A5_te_E3", c(-1.0, -0.5, -0.3, -0.1, 0.2), P5, -Inf, Inf, "A"))
add(run_single("A5_het_E1", c(0.001, 0.02, 0.08, 0.20, 0.50), P5, 0, Inf, "A"))
add(run_single("A5_br_E1", c(0.02, 0.05, 0.10, 0.20, 0.40), P5, 0, 1, "A"))
add(run_single("A5_br_E2", c(0.03, 0.06, 0.12, 0.18, 0.35), P5, 0, 1, "A"))

# ---------- G. worked example (MYPAN) ----------
PW <- c(.05, .25, .75, .95)
add(run_single("G_MYPAN_pC", c(0.30, 0.50, 0.78, 0.91), PW, 0, 1, "G"))
add(run_single("G_MYPAN_pM", c(0.21, 0.41, 0.74, 0.90), PW, 0, 1, "G"))

# ---------- D. roulette (SHELF elicit() convention) ----------
CHIPS <- list(c(1,2,3,4,5,4,3,2,1,0), c(0,0,2,5,8,5,2,0,0,0), c(3,3,3,3,3,3,3,3,3,3), c(0,1,0,4,6,0,3,1,0,0),
              c(10,6,3,1,0,0,0,0,0,0), c(0,0,0,0,0,1,3,6,10,0), c(2,0,0,0,6,0,0,0,2,0), c(0,0,0,5,10,5,0,0,0,0),
              c(1,1,1,1,12,1,1,1,1,0), c(0,2,4,6,8,6,4,2,0,0))
rl <- 0; ru <- 100; nb <- 10; bw <- (ru - rl) / nb
bin.right <- seq(from = rl + bw, to = ru, length = nb)
for (k in seq_along(CHIPS)) {
  ch <- CHIPS[[k]]; allp <- cumsum(ch) / sum(ch); ne <- allp > 0 & allp < 1
  v <- bin.right[ne]; p <- allp[ne]
  r <- run_single(sprintf("D_roulette_%02d", k), v, p, rl, ru, "D", list(chips = ch, rmin = rl, rmax = ru, nbins = nb))
  r$cfg$kind <- "roulette"; r$cfg$chips <- ch; r$cfg$rmin <- rl; r$cfg$rmax <- ru; r$cfg$nbins <- nb
  add(r)
}

# ---------- E. infeasible probes ----------
probe <- function(id, vals, probs, lower = -Inf, upper = Inf, tdf = TDF, raw = NULL) {
  r <- run_single(id, vals, probs, lower, upper, "E")
  r$cfg$kind <- "probe"; r$cfg$tdf <- tdf; if (!is.null(raw)) r$cfg$raw <- raw
  if (tdf != TDF) {
    res <- tryCatch(fitdist(vals, probs, lower = lower, upper = upper, tdf = tdf), error = function(e) e)
    r$ref <- if (inherits(res, "error")) list(id = id, refused = TRUE, reason = conditionMessage(res)) else list(id = id, refused = FALSE)
  }
  if (!is.null(raw)) r$ref <- list(id = id, refused = TRUE, reason = "non-numeric value (R: NA)")
  r$ref$probe <- TRUE
  add(r)
}
probe("E01_prob_gt1", c(1, 2, 3), c(.25, .5, 1.2))
probe("E02_prob_lt0", c(1, 2, 3), c(-.1, .5, .75))
probe("E03_val_below_lower", c(-1, 2, 3), c(.25, .5, .75), lower = 0)
probe("E04_val_above_upper", c(1, 2, 3), c(.25, .5, .75), upper = 2.5)
probe("E05_tdf_le0", c(1, 2, 3), c(.25, .5, .75), tdf = 0)
probe("E06_probs_descending", c(1, 2, 3), c(.75, .5, .25))
probe("E07_vals_tied", c(1, 2, 2), c(.25, .5, .75))
probe("E08_probs_0_1_only", c(1, 2, 3), c(0, 1, 1))
probe("E09_no_prob_below_0.4", c(1, 2, 3), c(.45, .6, .8), lower = 0)
probe("E10_no_prob_above_0.6", c(1, 2, 3), c(.1, .3, .55), lower = 0)
probe("E11_non_numeric", c(1, NA, 3), c(.25, .5, .75), raw = c("1", "abc", "3"))
probe("E12_vals_descending", c(3, 2, 1), c(.25, .5, .75))

# ---------- C. pools ----------
pools <- list(); poolrefs <- list()
mkfit <- function(members) {
  V <- sapply(members, `[[`, "vals"); P <- sapply(members, `[[`, "probs")
  lo <- sapply(members, `[[`, "lower"); up <- sapply(members, `[[`, "upper")
  fitdist(V, P, lower = lo, upper = up, tdf = TDF)
}
pool_ref <- function(id, fit, members, w, d, meta) {
  ne <- length(members)
  dd <- if (d == "best") sapply(seq_len(ne), function(i) best9(fit, i)$best) else rep(d, ne)
  q01 <- sapply(seq_len(ne), function(i) expertquantiles(fit, 0.01, dd[i], ex = i))
  q99 <- sapply(seq_len(ne), function(i) expertquantiles(fit, 0.99, dd[i], ex = i))
  q05 <- sapply(seq_len(ne), function(i) expertquantiles(fit, 0.05, dd[i], ex = i))
  q95 <- sapply(seq_len(ne), function(i) expertquantiles(fit, 0.95, dd[i], ex = i))
  xc <- seq(min(q05), max(q95), length.out = 7)
  lo <- fit$limits[, 1]; up <- fit$limits[, 2]
  xl <- if (min(lo) > -Inf) min(lo) else min(q01)
  xu <- if (max(up) < Inf) max(up) else max(q99)
  xd <- seq(xl, xu, length.out = 200)
  qq <- c(0.05, 0.25, 0.5, 0.75, 0.95)
  pc <- plinearpool(fit, xc, d = dd, w = w)
  pq <- qlinearpool(fit, qq, d = dd, w = w)
  wn <- w / sum(w)
  fx <- rowSums(sapply(seq_len(ne), function(i) wn[i] * sapply(xd, function(x) expertdensity(fit, dd[i], ex = i, pl = x, pu = x, nx = 1)$fx[1])))
  experts <- lapply(seq_len(ne), function(i) {
    f <- dd[i]; par <- as.numeric(fit[[SLOT[f]]][i, ]); if (f %in% c("t", "logt", "mirrorlogt")) par <- par[1:2]
    list(family = f, params = par, lower = fin(lo[i]), upper = fin(up[i]))
  })
  list(cfg = list(id = id, kind = "pool", group = "C", members = members, w = w, d = d, xc = xc, q = qq, xd = xd, tdf = TDF, meta = meta),
       ref = list(id = id, refused = FALSE, families_used = dd, experts = experts, pcdf = numv(pc), pq = numv(pq), pdens = numv(fx)))
}
add_pool <- function(r) { pools[[length(pools) + 1]] <<- r$cfg; poolrefs[[length(poolrefs) + 1]] <<- r$ref }
CLS <- list(real = c("N01", "N10", "t3"), pos = c("G2", "G9", "LN1", "LN0"), unit = c("B25", "B3070", "B0808"))
for (cell in names(gridcells)) {
  gc <- gridcells[[cell]]
  sets <- list()
  for (cl in names(CLS)) {
    nm <- CLS[[cl]][CLS[[cl]] %in% names(gc)]
    if (length(nm) >= 2) for (k in 1:(length(nm) - 1)) sets[[length(sets) + 1]] <- nm[k:(k + 1)]
    if (length(nm) >= 3) sets[[length(sets) + 1]] <- nm[1:3]
  }
  for (s in sets) {
    members <- lapply(s, function(n) c(gc[[n]], list(gen = n)))
    fit <- tryCatch(mkfit(members), error = function(e) NULL)
    if (is.null(fit)) { excluded[[length(excluded) + 1]] <- list(id = paste("C", cell, paste(s, collapse = "+")), reason = "fitdist error"); next }
    mem <- lapply(members, function(m) list(vals = m$vals, probs = m$probs, lower = fin(m$lower), upper = fin(m$upper), gen = m$gen))
    for (wn in c("eq", "w2")) for (d in c("best", "normal")) {
      w <- if (wn == "eq") rep(1, length(s)) else c(2, rep(1, length(s) - 1))
      id <- paste("C", cell, paste(s, collapse = "+"), wn, d, sep = "_")
      add_pool(pool_ref(id, fit, mem, w, d, list(cell = cell)))
    }
  }
}
# SHELF Rd pooling examples (A4) and the page's multi-expert examples (A5)
A4m <- list(list(vals = c(30, 40, 50), probs = c(.25, .5, .75), lower = 0, upper = 100),
            list(vals = c(20, 25, 35), probs = c(.25, .5, .75), lower = 0, upper = 100))
fitA4 <- mkfit(A4m)
for (w in list(c(1, 1), c(0.7, 0.3), c(2, 1))) for (d in c("best", "gamma")) {
  r <- pool_ref(sprintf("A4_pool_w%s_%s", paste(w, collapse = "-"), d), fitA4, lapply(A4m, function(m) list(vals = m$vals, probs = m$probs, lower = m$lower, upper = m$upper)), w, d, list())
  # the Rd example points themselves
  r$cfg$xc <- c(20, 50, 80); r$ref$pcdf <- numv(plinearpool(fitA4, c(20, 50, 80), d = r$ref$families_used, w = w))
  r$cfg$q <- c(0.05, 0.5, 0.95); r$ref$pq <- numv(qlinearpool(fitA4, c(0.05, 0.5, 0.95), d = r$ref$families_used, w = w))
  r$cfg$group <- "A"; add_pool(r)
}
A5te <- list(list(vals = c(-0.8, -0.4, -0.2, 0.0, 0.3), probs = P5, lower = -Inf, upper = Inf),
             list(vals = c(-0.6, -0.3, -0.15, 0.05, 0.4), probs = P5, lower = -Inf, upper = Inf),
             list(vals = c(-1.0, -0.5, -0.3, -0.1, 0.2), probs = P5, lower = -Inf, upper = Inf))
A5br <- list(list(vals = c(0.02, 0.05, 0.10, 0.20, 0.40), probs = P5, lower = 0, upper = 1),
             list(vals = c(0.03, 0.06, 0.12, 0.18, 0.35), probs = P5, lower = 0, upper = 1))
for (nm in c("te", "br")) {
  m <- if (nm == "te") A5te else A5br
  fit <- mkfit(m)
  mem <- lapply(m, function(e) list(vals = e$vals, probs = e$probs, lower = fin(e$lower), upper = fin(e$upper)))
  for (d in c("best", "normal")) { r <- pool_ref(paste0("A5_pool_", nm, "_", d), fit, mem, rep(1, length(m)), d, list()); r$cfg$group <- "A"; add_pool(r) }
}
# pooling probes (weights)
for (pw in list(list(id = "E13_pool_weights_zero", w = c(0, 0)), list(id = "E14_pool_weight_negative", w = c(-1, 2)))) {
  e <- tryCatch(plinearpool(fitA4, c(20, 50, 80), w = pw$w), error = function(e) e)
  pools[[length(pools) + 1]] <- list(id = pw$id, kind = "poolprobe", group = "E", members = lapply(A4m, function(m) list(vals = m$vals, probs = m$probs, lower = m$lower, upper = m$upper)), w = pw$w, d = "best", xc = c(20, 50, 80), q = numeric(0), xd = numeric(0), tdf = TDF)
  poolrefs[[length(poolrefs) + 1]] <- list(id = pw$id, refused = inherits(e, "error"), reason = if (inherits(e, "error")) conditionMessage(e) else "", probe = TRUE)
}

info <- list(R = R.version.string, SHELF = as.character(packageVersion("SHELF")), jsonlite = as.character(packageVersion("jsonlite")),
             created = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), excluded = excluded)
write_json(list(info = info, single = configs, pools = pools), file.path(outdir, "corpus.json"), auto_unbox = TRUE, digits = I(17), null = "null", na = "null", pretty = FALSE)
write_json(list(info = info, single = refs, pools = poolrefs), file.path(outdir, "reference.json"), auto_unbox = TRUE, digits = I(17), null = "null", na = "null", pretty = FALSE)
cat(sprintf("corpus: %d single/roulette/probe configurations, %d pools (incl. probes), %d excluded\n", length(configs), length(pools), length(excluded)))
