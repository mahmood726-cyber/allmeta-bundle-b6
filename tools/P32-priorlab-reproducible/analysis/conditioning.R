# conditioning.R — how well is SHELF's own fitdist() output determined? For every single-expert configuration the fit is
# repeated with every elicited value multiplied by (1 + 2^-52) (one unit in the last place) and the largest relative change
# in each family's parameters is recorded. Large changes mean the least-squares minimum is flat at rounding level, so the
# Nelder-Mead vertex returned is set by floating-point noise rather than by the data.
#   Rscript --no-environ analysis/conditioning.R <outdir> [<R library>]
args <- commandArgs(TRUE)
outdir <- args[1]
if (length(args) > 1) .libPaths(c(args[2], .libPaths()))
suppressPackageStartupMessages({ library(SHELF); library(jsonlite) })
FAM <- c("normal", "t", "gamma", "lognormal", "logt", "beta", "mirrorgamma", "mirrorlognormal", "mirrorlogt")
SLOT <- c(normal = "Normal", t = "Student.t", gamma = "Gamma", lognormal = "Log.normal", logt = "Log.Student.t",
          beta = "Beta", mirrorgamma = "mirrorgamma", mirrorlognormal = "mirrorlognormal", mirrorlogt = "mirrorlogt")
corpus <- fromJSON("data/corpus.json", simplifyVector = FALSE)
lim <- function(x, d) if (is.null(x)) d else as.numeric(x)
rows <- list()
for (cfg in corpus$single) {
  v <- as.numeric(unlist(cfg$vals)); p <- as.numeric(unlist(cfg$probs))
  if (any(is.na(v)) || identical(cfg$kind, "probe")) next
  lo <- lim(cfg$lower, -Inf); up <- lim(cfg$upper, Inf)
  f0 <- tryCatch(fitdist(v, p, lower = lo, upper = up, tdf = cfg$tdf), error = function(e) NULL)
  v1 <- v * (1 + 2^-52); v1 <- pmin(pmax(v1, lo), up)
  f1 <- tryCatch(fitdist(v1, p, lower = lo, upper = up, tdf = cfg$tdf), error = function(e) NULL)
  if (is.null(f0) || is.null(f1) || is.na(f0$ssq[1, "normal"])) next
  for (f in FAM) {
    if (is.na(f0$ssq[1, f]) || is.na(f1$ssq[1, f])) next
    a <- as.numeric(f0[[SLOT[f]]][1, 1:2]); b <- as.numeric(f1[[SLOT[f]]][1, 1:2])
    rows[[length(rows) + 1]] <- data.frame(id = cfg$id, family = f, ssq = f0$ssq[1, f], ulp_param_change = max(abs(a - b) / pmax(1, abs(a))))
  }
}
d <- do.call(rbind, rows)
write.csv(d, file.path(outdir, "conditioning.csv"), row.names = FALSE)
cat(sprintf("%d fitted families; parameter change under a 1-ulp input perturbation: median %.2g, max %.2g; %d exceed 1e-6\n",
            nrow(d), median(d$ulp_param_change), max(d$ulp_param_change), sum(d$ulp_param_change > 1e-6)))
print(d[order(-d$ulp_param_change), ][1:15, ], digits = 4, row.names = FALSE)
