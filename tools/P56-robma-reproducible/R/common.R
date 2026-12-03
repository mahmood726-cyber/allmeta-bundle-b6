# Shared settings: lane-local library first, pinned versions asserted (fail closed).
.libPaths(c(normalizePath(file.path("..", "Rlib"), mustWork = FALSE), .libPaths()))
if (nzchar(Sys.getenv("P56_RLIB"))) .libPaths(c(Sys.getenv("P56_RLIB"), .libPaths()))
PINS <- c(R = "4.6.0", jsonlite = "2.0.0", BayesTools = "0.3.0", metaBMA = "0.6.9", metafor = "5.2.1")
PINS_STOCH <- c(RoBMA = "4.0.0")
check_versions <- function(pins = PINS) {
  got <- sapply(names(pins), function(p) if (p == "R") paste(R.version$major, R.version$minor, sep = ".") else
    tryCatch(as.character(packageVersion(p)), error = function(e) "MISSING"))
  bad <- names(pins)[got != pins]
  if (length(bad)) { cat("VERSION CHECK FAILED:", paste0(bad, " want ", pins[bad], " got ", got[bad], collapse = "; "), "\n"); quit(status = 3) }
  invisible(got)
}
lse <- function(x) { m <- max(x); if (!is.finite(m)) return(m); m + log(sum(exp(x - m))) }
# Tolerances (PREREG section 4)
TOL_DET  <- 1e-9   # closed-form components, relative to max(1, |R|)
TOL_QUAD <- 1e-6   # quadrature outputs of the page, relative to max(1, |R|) (log scale for likelihoods / BFs)
TIMEOUT_MS <- 120000
