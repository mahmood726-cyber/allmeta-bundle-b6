# tie_diagnostic.R — for every single-expert beta fit, is SHELF's optimisation problem symmetric in (shape1, shape2)?
# If the scaled elicited values and probabilities are symmetric about 1/2 (v_i -> 1 - v_i maps p_i -> 1 - p_i), the
# least-squares objective satisfies f(a, b) = f(b, a). SHELF's starting point has a = b, so Nelder-Mead's first simplex has
# two vertices, (a + s, b) and (a, b + s), with mathematically equal objective values; which one optim() treats as worse is
# decided by rounding in pbeta(). The script prints, for each configuration with a fitted beta: symmetric (TRUE/FALSE),
# start a = b, and the relative difference between the two vertex values as R computes them.
#   Rscript --no-environ analysis/tie_diagnostic.R [<R library>]       (run from the archive root)
args <- commandArgs(TRUE)
if (length(args)) .libPaths(c(args[1], .libPaths()))
suppressPackageStartupMessages(library(jsonlite))
corpus <- fromJSON("data/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("data/reference.json", simplifyVector = FALSE)
rs <- setNames(ref$single, vapply(ref$single, `[[`, "", "id"))
out <- list()
for (cfg in corpus$single) {
  r <- rs[[cfg$id]]
  if (isTRUE(r$refused) || !isTRUE(r$families$beta$fitted)) next
  v <- as.numeric(unlist(cfg$vals)); p <- as.numeric(unlist(cfg$probs)); lo <- as.numeric(cfg$lower); up <- as.numeric(cfg$upper)
  inc <- p > 0 & p < 1; v <- v[inc]; p <- p[inc]
  vs <- (v - lo) / (up - lo)
  sym <- length(vs) == length(rev(vs)) && isTRUE(all.equal(vs, 1 - rev(vs), tolerance = 1e-12)) && isTRUE(all.equal(p, 1 - rev(p), tolerance = 1e-12))
  minq <- qnorm(min(p)); maxq <- qnorm(max(p))
  m <- (min(v) * maxq - max(v) * minq) / (maxq - minq); vv <- ((max(v) - min(v)) / (maxq - minq))^2
  ms <- (m - lo) / (up - lo); v2 <- vv / (up - lo)^2
  alp <- abs(ms^3 / v2 * (1 / ms - 1) - ms); bet <- abs(alp / ms - alp)
  st <- c(log(alp), log(bet)); step <- max(0.1 * abs(st)); if (step == 0) step <- 0.1
  f <- function(par) sum((pbeta(vs, exp(par[1]), exp(par[2])) - p)^2)
  f2 <- f(st + c(step, 0)); f3 <- f(st + c(0, step))
  out[[length(out) + 1]] <- data.frame(id = cfg$id, symmetric = sym, start_equal = isTRUE(all.equal(alp, bet, tolerance = 1e-12)),
                                       vertex_rel_diff = abs(f2 - f3) / max(f2, f3))
}
d <- do.call(rbind, out)
fails <- c("B_S2_L1_exact_B0808", "B_S2_L1_round2_B0808", "B_S2_L2_exact_t3")
d$app_differs <- d$id %in% fails
write.csv(d, "results/tie-diagnostic.csv", row.names = FALSE)
cat(sprintf("beta fits: %d; symmetric problems: %d (start a = b in %d); vertex values tied within 1e-13 relative: %d\n",
            nrow(d), sum(d$symmetric), sum(d$symmetric & d$start_equal), sum(d$vertex_rel_diff < 1e-13)))
print(d[d$symmetric | d$app_differs, ], row.names = FALSE, digits = 3)
