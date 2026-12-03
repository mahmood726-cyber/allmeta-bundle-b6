# Shared settings: lane-local library first, pinned versions asserted (fail closed).
.libPaths(c(normalizePath(file.path("..", "Rlib"), mustWork = FALSE), .libPaths()))
if (nzchar(Sys.getenv("P47_RLIB"))) .libPaths(c(Sys.getenv("P47_RLIB"), .libPaths()))
PINS <- c(R = "4.6.0", bayesmeta = "3.5", metafor = "5.2.1", jsonlite = "2.0.0")
check_versions <- function() {
  got <- c(R = paste(R.version$major, R.version$minor, sep = "."),
           sapply(names(PINS)[-1], function(p) tryCatch(as.character(packageVersion(p)), error = function(e) "MISSING")))
  bad <- names(PINS)[got[names(PINS)] != PINS]
  if (length(bad)) { cat("VERSION CHECK FAILED:", paste0(bad, " want ", PINS[bad], " got ", got[bad], collapse = "; "), "\n"); quit(status = 3) }
  invisible(got)
}
# Pre-registered tolerances (PREREG section 4)
TOL_EXACT <- 1e-9     # conjugate / closed-form quantities, relative to max(1, |R|)
TOL_QUAD  <- 1e-6     # quantities defined by an integral over tau, relative to max(1, |R|)
TOL_DIRECT <- 1e-4    # oracle self-check S1: bayesmeta DIRECT mixture (default accuracy) vs quadrature
MC_ALPHA  <- 0.05     # family-wise false-failure rate for the Monte Carlo checks
MC_REPS   <- 50L      # replicate runs per MCMC configuration
