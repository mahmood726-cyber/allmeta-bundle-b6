# compare(capture, ref, corpus) -> one row per check (PREREG section 5). Deterministic tiers only (D, Q, display, spec).
num <- function(x) {
  if (is.null(x)) return(NA_real_)
  if (is.character(x)) return(switch(x, Infinity = Inf, "-Infinity" = -Inf, "NaN" = NaN, suppressWarnings(as.numeric(x))))
  as.numeric(x)
}
lg <- function(x) { x <- num(x); if (is.na(x) || x <= 0 || !is.finite(x)) NA_real_ else log(x) }   # log of a page value; 0/Inf/NaN -> NA (fails)
# JavaScript toFixed / toExponential(3) of the R reference value, with a tie flag when the reference lies within
# its own tolerance band of a rounding boundary (such checks are listed, not failed)
fixed_str <- function(x, d) if (!is.finite(x)) "—" else sprintf("%.*f", d, x)
near_boundary <- function(x, d, band) { z <- x * 10^d; abs((z - floor(z)) - 0.5) * 10^(-d) <= band }
exp_str <- function(logm) {   # value given on the natural-log scale; works below the double range
  l10 <- logm / log(10); e <- floor(l10); mant <- 10^(l10 - e)
  if (round(mant, 3) >= 10) { e <- e + 1; mant <- mant / 10 }
  paste0(sprintf("%.3f", mant), "e", if (e >= 0) "+" else "-", abs(e))
}
exp_tie <- function(logm, band) { l10 <- logm / log(10); mant <- 10^(l10 - floor(l10)); near_boundary(mant, 3, mant * band) }
bfword <- function(bf) if (bf > 100) "extreme" else if (bf > 10) "strong" else if (bf > 3) "moderate" else if (bf > 1) "weak" else "favours null"
grab <- function(html, re) { if (is.null(html) || !is.character(html)) return(NA_character_); m <- regmatches(html, regexec(re, html, perl = TRUE))[[1]]; if (length(m) < 2) NA_character_ else m[2] }

# amend = FALSE: the comparison exactly as pre-registered (PREREG commit 654e93d).
# amend = TRUE:  post hoc amendments A1 (tie rule) and A2 (log-scale exports) of PREREG.md.
compare <- function(cap, ref, corpus, amend = FALSE) {
  # A2: use the page's log-scale export when present (natural-scale doubles cannot hold e.g. exp(-966))
  lml <- function(L, m) if (amend && !is.null(L$logMarginal[[m]])) num(L$logMarginal[[m]]) else lg(L$marginal[[m]])
  lbf <- function(L, nat, lname) if (amend && !is.null(L[[lname]])) num(L[[lname]]) else lg(L[[nat]])
  # A1: a display check is a tie only if (pre-registered condition) the reference's tolerance band reaches a rounding
  # boundary AND (added) the shown value itself lies within that band, widened by half a unit of the shown last digit
  shown_log <- function(s) { m <- regmatches(s, regexec("^([0-9.]+)e([+-][0-9]+)$", s))[[1]]
    if (length(m) < 3) NA_real_ else log(as.numeric(m[2])) + as.numeric(m[3]) * log(10) }
  tie_fixed <- function(shown, x, d, band) { v0 <- is.finite(x) && near_boundary(x, d, band); if (!amend) return(v0)
    sv <- suppressWarnings(as.numeric(shown)); v0 && isTRUE(abs(sv - x) <= band + 0.5 * 10^(-d)) }
  tie_exp <- function(shown, logm, band) { v0 <- exp_tie(logm, band); if (!amend) return(v0)
    sl <- if (is.na(shown)) NA_real_ else shown_log(shown); v0 && isTRUE(abs(sl - logm) <= band + 5e-4) }
  tie_word <- function(shown, l, b) { v0 <- any(abs(l - log(c(1, 3, 10, 100))) <= b); if (!amend) return(v0)
    v0 && !is.na(shown) && (identical(shown, bfword(exp(l - b))) || identical(shown, bfword(exp(l + b)))) }
  rows <- list()
  add <- function(item, tier, q, app, r, pass, tol = NA_real_, tie = FALSE, note = "") rows[[length(rows) + 1]] <<-
    data.frame(item = item, tier = tier, quantity = q, app = as.character(app), ref = as.character(r),
               absdiff = suppressWarnings(abs(as.numeric(app) - as.numeric(r))), tol = tol,
               pass = isTRUE(pass) || isTRUE(tie), tie = isTRUE(tie), note = note, stringsAsFactors = FALSE)
  numchk <- function(item, tier, q, a, r, tolrel) { t <- tolrel * max(1, abs(r))
    add(item, tier, q, a, r, is.finite(a) && is.finite(r) && abs(a - r) <= t, t) }
  for (d in corpus$datasets) {
    id <- d$id; o <- ref$datasets[[id]]; ci <- cap$items[[id]]
    res <- if (is.null(ci)) NULL else ci$result
    if (is.null(res) || is.null(res$last)) {
      why <- if (is.null(ci)) "configuration missing from capture" else if (!is.null(ci$failure)) paste("no result:", ci$failure) else "no result object"
      for (q in c("repeat", "D:logml_H0FE", paste0("Q:", c("logml_H1FE", "logml_H0RE", "logml_H1RE", "logBF_effect", "logBF_hetero",
              "post_H0FE", "post_H1FE", "post_H0RE", "post_H1RE", "pIncl_effect", "pIncl_hetero", "muMA")),
              paste0("display:", 1:13), "spec:bfword_effect", "spec:bfword_hetero", "spec:k", "spec:rscript_y", "spec:rscript_se"))
        add(id, sub(":.*", "", q), q, NA, NA, FALSE, note = why)
      next
    }
    L <- res$last
    add(id, "repeat", "3 runs identical", ci$identical_runs, TRUE, isTRUE(ci$identical_runs))
    numchk(id, "D", "logml_H0FE", lml(L, "H0FE"), o$logml$H0FE, TOL_DET)
    for (m in c("H1FE", "H0RE", "H1RE")) numchk(id, "Q", paste0("logml_", m), lml(L, m), o$logml[[m]], TOL_QUAD)
    numchk(id, "Q", "logBF_effect", lbf(L, "bfEffect", "logBfEffect"), o$logBFe, TOL_QUAD)
    numchk(id, "Q", "logBF_hetero", lbf(L, "bfHetero", "logBfHetero"), o$logBFh, TOL_QUAD)
    for (m in c("H0FE", "H1FE", "H0RE", "H1RE")) numchk(id, "Q", paste0("post_", m), num(L$postProb[[m]]), o$post[[m]], TOL_QUAD)
    numchk(id, "Q", "pIncl_effect", num(L$pInclEffect), o$pInclEffect, TOL_QUAD)
    numchk(id, "Q", "pIncl_hetero", num(L$pInclHetero), o$pInclHetero, TOL_QUAD)
    numchk(id, "Q", "muMA", num(L$muMA), o$muMA, TOL_QUAD)
    ## display (what a reader sees)
    h <- res$headline; tb <- res$table
    bfe <- exp(o$logBFe); bfh <- exp(o$logBFh)
    shown <- list(
      list("BF10 effect (2 dp)", grab(h, "BF<sub>10</sub> = <strong>([^<]*)</strong>"), bfe, 2, bfe * TOL_QUAD * max(1, abs(o$logBFe))),
      list("P(effect) (3 dp)", grab(h, "P\\(effect\\) = ([^<]*)<br>"), o$pInclEffect, 3, TOL_QUAD),
      list("BF heterogeneity (2 dp)", grab(h, "Heterogeneity: BF = <strong>([^<]*)</strong>"), bfh, 2, bfh * TOL_QUAD * max(1, abs(o$logBFh))),
      list("P(tau>0) (3 dp)", grab(h, "P\\(τ&gt;0\\) = ([^<]*)<br>"), o$pInclHetero, 3, TOL_QUAD),
      list("model-averaged effect (4 dp)", grab(h, "Model-averaged effect = <strong>([^<]*)</strong>"), o$muMA, 4, TOL_QUAD))
    for (s in shown) { exp_s <- fixed_str(s[[3]], s[[4]]); tie <- tie_fixed(s[[2]], s[[3]], s[[4]], s[[5]])
      add(id, "display", s[[1]], s[[2]], exp_s, identical(s[[2]], exp_s), tie = tie && !identical(s[[2]], exp_s)) }
    trs <- regmatches(tb, gregexpr("<tr>(.*?)</tr>", tb))[[1]]
    labs <- c(H0FE = "H0 · fixed", H1FE = "H1 · fixed", H0RE = "H0 · random", H1RE = "H1 · random")
    for (j in seq_along(labs)) { m <- names(labs)[j]
      cells <- if (length(trs) >= j) regmatches(trs[j], gregexpr("<td>(.*?)</td>", trs[j]))[[1]] else character(0)
      cells <- gsub("</?td>", "", cells)
      pe <- fixed_str(o$post[[m]], 3)
      got <- if (length(cells) >= 3 && cells[1] == labs[[j]]) cells[2] else NA; pt <- tie_fixed(got, o$post[[m]], 3, TOL_QUAD)
      add(id, "display", paste("table post", m, "(3 dp)"), got, pe, identical(got, pe), tie = pt && !identical(got, pe))
      me <- exp_str(o$logml[[m]])
      got <- if (length(cells) >= 3 && cells[1] == labs[[j]]) cells[3] else NA
      mt <- tie_exp(got, o$logml[[m]], TOL_QUAD * max(1, abs(o$logml[[m]])))
      add(id, "display", paste("table marginal", m, "(toExponential 3)"), got, me, identical(got, me), tie = mt && !identical(got, me))
    }
    ## specification checks (the page's own stated rules)
    for (w in list(list("bfword_effect", bfe, o$logBFe), list("bfword_hetero", bfh, o$logBFh))) {
      gotw <- grab(h, if (w[[1]] == "bfword_effect") "BF<sub>10</sub> = <strong>[^<]*</strong> <span class='chip [yn]'>([^<]*)</span>" else
                         "Heterogeneity: BF = <strong>[^<]*</strong> <span class='chip [yn]'>([^<]*)</span>")
      expw <- bfword(w[[2]]); tie <- tie_word(gotw, w[[3]], TOL_QUAD * max(1, abs(w[[3]])))
      add(id, "spec", w[[1]], gotw, expw, identical(gotw, expw), tie = tie && !identical(gotw, expw))
    }
    add(id, "spec", "k reported", num(L$k), length(d$yi), identical(num(L$k), as.numeric(length(d$yi))))
    rs <- res$rscript
    gy <- tryCatch(eval(parse(text = grab(rs, "(?m)^y  <- (c\\([^)]*\\))"))), error = function(e) NULL)
    gs <- tryCatch(eval(parse(text = grab(rs, "(?m)^se <- (c\\([^)]*\\))"))), error = function(e) NULL)
    add(id, "spec", "R script y equals the study effects", paste(gy, collapse = " "), paste(unlist(d$yi), collapse = " "), identical(gy, as.numeric(unlist(d$yi))))
    add(id, "spec", "R script se equals the study SEs", paste(gs, collapse = " "), paste(unlist(d$sei), collapse = " "), identical(gs, as.numeric(unlist(d$sei))))
  }
  for (p in corpus$probes) {
    ci <- cap$items[[p$id]]; res <- if (is.null(ci)) NULL else ci$result
    if (p$kind == "refusal") {
      ok <- !is.null(res) && is.null(res$last) && identical(res$headlineText, p$expect)
      add(p$id, "spec", "refusal message and no result", if (is.null(res)) NA else res$headlineText, p$expect, ok)
    } else {
      o <- ref$probes[[p$id]]; L <- if (is.null(res)) NULL else res$last
      add(p$id, "spec", "rows kept by the parse rule", if (is.null(L)) NA else num(L$k), length(p$yi), !is.null(L) && identical(num(L$k), as.numeric(length(p$yi))))
      for (q in list(list("logBF_effect", "bfEffect", "logBFe", "logBfEffect"), list("logBF_hetero", "bfHetero", "logBFh", "logBfHetero")))
        numchk(p$id, "Q", q[[1]], if (is.null(L)) NA else lbf(L, q[[2]], q[[4]]), o[[q[[3]]]], TOL_QUAD)
      numchk(p$id, "Q", "muMA", if (is.null(L)) NA else num(L$muMA), o$muMA, TOL_QUAD)
    }
  }
  ## D1 prior densities and D3 quadrature routine
  D1 <- cap$D1
  for (j in seq_along(ref$D1$grid)) numchk("D1", "D", sprintf("normal prior density at %.2f", ref$D1$grid[[j]]),
    if (is.null(D1)) NA else num(D1$normal[[j]]), num(ref$D1$normal[[j]]), TOL_DET)
  for (j in seq_along(ref$D1$gpos)) numchk("D1", "D", sprintf("half-normal prior density at %.2f", ref$D1$gpos[[j]]),
    if (is.null(D1)) NA else num(D1$halfnormal[[j]]), num(ref$D1$halfnormal[[j]]), TOL_DET)
  for (nm in names(ref$D3)) numchk("D3", "D", paste("adaptive Simpson:", ref$D3[[nm]]$f),
    if (is.null(cap$D3)) NA else num(cap$D3[[nm]]), num(ref$D3[[nm]]$value), TOL_DET)
  do.call(rbind, rows)
}
