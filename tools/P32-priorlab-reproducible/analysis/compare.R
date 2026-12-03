# compare.R — enumerates every pre-registered check from the corpus and the SHELF reference (so every page variant faces
# the same N), looks up what the page computed (results/app-<variant>.json) and applies the PREREG tolerances.
# A value the page does not compute counts as a failure.  d = |app - R| / max(1, |R|).
TOL_CLOSED <- 1e-9
TOL_ITER <- 1e-6
FAM <- c("normal", "t", "gamma", "lognormal", "logt", "beta", "mirrorgamma", "mirrorlognormal", "mirrorlogt")

dec <- function(v) {                       # JSON value(s) -> numeric, with "Inf"/"-Inf"/"NaN" strings and nulls
  if (is.null(v)) return(NULL)
  vapply(v, function(x) if (is.null(x)) NA_real_ else if (is.character(x)) switch(x, "Inf" = Inf, "-Inf" = -Inf, "NaN" = NaN, NA_real_) else as.numeric(x), numeric(1))
}
reldiff <- function(app, r) {
  n <- length(r); if (is.null(app) || length(app) != n) return(rep(NA_real_, n))
  out <- abs(app - r) / pmax(1, abs(r))
  same <- (is.infinite(app) & is.infinite(r) & sign(app) == sign(r)) | (is.nan(app) & is.nan(r)) | (is.na(app) & is.na(r) & !is.nan(app) & !is.nan(r))
  out[same] <- 0
  out
}
new_acc <- function() { e <- new.env(); e$rows <- list(); e$n <- 0L; e$excluded <- list(); e }
# rows are kept as plain vectors (one list element per call) and bound once at the end
add_rows <- function(acc, id, group, quantity, family, k, ref, app, diff, tol) {
  n <- length(k)
  acc$n <- acc$n + 1L
  acc$rows[[acc$n]] <- list(id = rep(as.character(id), n), group = rep(as.character(group), n), quantity = rep(quantity, n),
                            family = rep(as.character(family), n), k = as.integer(k), ref = as.numeric(ref), app = as.numeric(app),
                            diff = as.numeric(diff), tol = rep(as.numeric(tol), n))
}
add_num <- function(acc, id, group, quantity, family, app, r, tol) {
  r <- as.numeric(r); d <- reldiff(app, r)
  add_rows(acc, id, group, quantity, family, seq_along(r), r, if (length(app) == length(r)) app else rep(NA_real_, length(r)), d, tol)
}
add_exact <- function(acc, id, group, quantity, family, app, r) {
  ok <- !is.null(app) && length(app) == length(r) && all(!is.na(app)) && all(app == r)
  add_rows(acc, id, group, quantity, family, 1L, NA_real_, NA_real_, if (ok) 0 else NA_real_, 0)
}
bind_rows <- function(rows) {
  cols <- c("id", "group", "quantity", "family", "k", "ref", "app", "diff", "tol")
  out <- lapply(setNames(cols, cols), function(cn) unlist(lapply(rows, `[[`, cn), use.names = FALSE))
  df <- as.data.frame(out, stringsAsFactors = FALSE)
  df$pass <- !is.na(df$diff) & df$diff <= df$tol
  df
}

compare_app <- function(corpus, ref, app) {
  acc <- new_acc()
  rs <- setNames(ref$single, vapply(ref$single, `[[`, "", "id"))
  as_ <- setNames(app$single, vapply(app$single, `[[`, "", "id"))
  for (cfg in corpus$single) {
    id <- cfg$id; r <- rs[[id]]; a <- as_[[id]]; g <- cfg$group
    if (is.null(r)) stop("reference missing for ", id)
    if (isTRUE(r$refused)) { add_exact(acc, id, g, "Refusal of infeasible input", "", isTRUE(a$refused), TRUE); next }
    add_exact(acc, id, g, "Refusal of infeasible input", "", identical(a$refused, FALSE), TRUE)   # feasible input must be accepted
    if (identical(cfg$kind, "roulette")) {
      add_num(acc, id, g, "Roulette values", "", dec(a$input$vals), dec(cfg$vals), TOL_CLOSED)
      add_num(acc, id, g, "Roulette probabilities", "", dec(a$input$probs), dec(cfg$probs), TOL_CLOSED)
    }
    tie_ok <- if (isTRUE(r$tie)) c(r$best, r$best_alt) else r$best
    add_exact(acc, id, g, "Best-fitting family", "", if (!is.null(a$best) && a$best %in% tie_ok) r$best else a$best, r$best)
    for (f in FAM) {
      rf <- r$families[[f]]; af <- a$families[[f]]
      add_exact(acc, id, g, "Families fitted", f, isTRUE(af$fitted), isTRUE(rf$fitted))
      if (!isTRUE(rf$fitted)) next
      ok_fit <- isTRUE(af$fitted)
      add_num(acc, id, g, "Fitted parameters", f, if (ok_fit) dec(af$params) else NULL, dec(rf$params), TOL_ITER)
      add_num(acc, id, g, "Sum of squares", f, if (ok_fit) dec(af$ssq) else NULL, dec(rf$ssq), TOL_ITER)
      ac <- a$cond[[f]]; ae <- a$e2e[[f]]
      add_num(acc, id, g, "Fitted quantiles (SHELF parameters)", f, dec(ac$q), dec(rf$q), TOL_CLOSED)
      add_num(acc, id, g, "Fitted probabilities (SHELF parameters)", f, dec(ac$p), dec(rf$p), TOL_CLOSED)
      add_num(acc, id, g, "Densities (SHELF parameters)", f, dec(ac$d), dec(rf$d), TOL_CLOSED)
      add_num(acc, id, g, "Fitted quantiles (app's own fit)", f, dec(ae$q), dec(rf$q), TOL_ITER)
      add_num(acc, id, g, "Fitted probabilities (app's own fit)", f, dec(ae$p), dec(rf$p), TOL_ITER)
      add_num(acc, id, g, "Densities (app's own fit)", f, dec(ae$d), dec(rf$d), TOL_ITER)
      # SHELF feedback() table at 3 significant digits
      sq <- dec(r$fb_sf3_q[[f]]); sp <- dec(r$fb_sf3_p[[f]])
      aq <- dec(ac$q); ap <- dec(ac$p)
      # Amendment 1 (PREREG): cells where SHELF's feedback() table contradicts SHELF's own expertprobs() (used by
      # plinearpool) are not compared with the table; they are listed and remain covered by the expertprobs() check above.
      bad <- !is.na(sp) & signif(dec(rf$p), 3) != sp
      if (any(bad)) acc$excluded[[length(acc$excluded) + 1]] <- data.frame(id = id, family = f, k = which(bad),
        x = dec(cfg$fv)[bad], feedback_table = sp[bad], expertprobs = dec(rf$p)[bad], stringsAsFactors = FALSE)
      add_num(acc, id, g, "feedback() table, 3 significant digits", f, if (is.null(aq)) NULL else signif(aq, 3), sq, 0)
      add_num(acc, id, g, "feedback() table, 3 significant digits", f, if (is.null(ap)) NULL else signif(ap, 3)[!bad], sp[!bad], 0)
    }
    # exported R code, evaluated now in R, must reproduce the page's density
    ex <- a$export; xe <- dec(cfg$xexport)
    # NB: parse(text = NULL) would read from stdin (i.e. the rest of an Rscript file), so a missing export is handled first
    rv <- if (!is.character(ex$rcode) || length(ex$rcode) != 1L) NULL else tryCatch({
      env <- new.env(parent = globalenv()); env$x <- xe
      eval(parse(text = ex$rcode), envir = env)
      if (exists("prior_density", envir = env, inherits = FALSE)) env$prior_density(xe) else get("prior", envir = env)
    }, error = function(e) NULL)
    ok_r <- !is.null(rv) && length(rv) == length(xe) && is.numeric(rv)
    ad <- dec(ex$d)
    d <- if (ok_r && length(ad) == length(xe)) reldiff(ad, rv) else rep(NA_real_, length(xe))
    add_rows(acc, id, g, "Exported R code (density)", if (is.null(ex$family)) "" else ex$family, seq_along(xe),
             if (ok_r) rv else rep(NA_real_, length(xe)), if (length(ad) == length(xe)) ad else rep(NA_real_, length(xe)), d, TOL_CLOSED)
  }
  rp <- setNames(ref$pools, vapply(ref$pools, `[[`, "", "id"))
  ap_ <- setNames(app$pools, vapply(app$pools, `[[`, "", "id"))
  for (cfg in corpus$pools) {
    id <- cfg$id; r <- rp[[id]]; a <- ap_[[id]]; g <- if (is.null(cfg$group)) "C" else cfg$group
    if (identical(cfg$kind, "poolprobe")) { add_exact(acc, id, g, "Refusal of infeasible input", "", isTRUE(a$refused), isTRUE(r$refused)); next }
    add_exact(acc, id, g, "Pool: family used per expert", "", unlist(a$families_used), unlist(r$families_used))
    add_num(acc, id, g, "Pooled CDF (SHELF fits)", "", dec(a$cond$pcdf), dec(r$pcdf), TOL_CLOSED)
    add_num(acc, id, g, "Pooled quantiles (SHELF fits)", "", dec(a$cond$pq), dec(r$pq), TOL_CLOSED)
    add_num(acc, id, g, "Pooled density (SHELF fits)", "", dec(a$cond$pdens), dec(r$pdens), TOL_CLOSED)
    add_num(acc, id, g, "Pooled CDF (app's own fits)", "", dec(a$e2e$pcdf), dec(r$pcdf), TOL_ITER)
    add_num(acc, id, g, "Pooled quantiles (app's own fits)", "", dec(a$e2e$pq), dec(r$pq), TOL_ITER)
    add_num(acc, id, g, "Pooled density (app's own fits)", "", dec(a$e2e$pdens), dec(r$pdens), TOL_ITER)
  }
  out <- bind_rows(acc$rows)
  attr(out, "excluded") <- if (length(acc$excluded)) do.call(rbind, acc$excluded) else NULL
  out
}

QUANTITY_ORDER <- c("Refusal of infeasible input", "Roulette values", "Roulette probabilities", "Families fitted", "Best-fitting family",
  "Fitted parameters", "Sum of squares", "Fitted quantiles (SHELF parameters)", "Fitted probabilities (SHELF parameters)",
  "Densities (SHELF parameters)", "feedback() table, 3 significant digits", "Fitted quantiles (app's own fit)",
  "Fitted probabilities (app's own fit)", "Densities (app's own fit)", "Exported R code (density)", "Pool: family used per expert",
  "Pooled CDF (SHELF fits)", "Pooled quantiles (SHELF fits)", "Pooled density (SHELF fits)", "Pooled CDF (app's own fits)",
  "Pooled quantiles (app's own fits)", "Pooled density (app's own fits)")
summarise_checks <- function(ch) {
  stopifnot(all(ch$quantity %in% QUANTITY_ORDER))
  s <- do.call(rbind, lapply(QUANTITY_ORDER, function(q) {
    x <- ch[ch$quantity == q, ]
    md <- suppressWarnings(max(x$diff[x$tol > 0 | x$quantity == "feedback() table, 3 significant digits"], na.rm = TRUE))
    data.frame(quantity = q, checks = nrow(x), passed = sum(x$pass), max_difference = if (is.finite(md)) md else NA_real_,
               tolerance = if (nrow(x)) max(x$tol) else NA_real_, stringsAsFactors = FALSE)
  }))
  s
}
