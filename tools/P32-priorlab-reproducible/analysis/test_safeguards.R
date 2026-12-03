# test_safeguards.R — plants defects and requires the gate to FAIL for each (PREREG "Gate").
#   Rscript --no-environ analysis/test_safeguards.R [<R library>]      (run from the archive root)
# The gate = every check passes AND the per-quantity counts equal expected/paper_values.json.
args <- setdiff(commandArgs(TRUE), "--write-log")
if (length(args)) .libPaths(c(args[1], .libPaths()))
suppressPackageStartupMessages(library(jsonlite))
source("analysis/compare.R"); source("analysis/versions.R")
corpus <- fromJSON("data/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("data/reference.json", simplifyVector = FALSE)
app <- fromJSON("results/app-fixed.json", simplifyVector = FALSE)
expected <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)$fixed
# same rule as validate.R: totals equal the pinned counts and the failing configurations are exactly the pinned set
gate <- function(corpus, ref, app) {
  ch <- compare_app(corpus, ref, app)
  same_fail <- identical(sort(unique(ch$id[!ch$pass])), sort(unlist(expected$failing_configurations)))
  list(pass = nrow(ch) == expected$checks && sum(ch$pass) == expected$passed && same_fail, n = nrow(ch), p = sum(ch$pass))
}
log <- character(0); ok_all <- TRUE
report <- function(name, g, must_pass) {
  ok <- identical(g$pass, must_pass)
  ok_all <<- ok_all && ok
  line <- sprintf("%-62s gate %s (%d/%d) -> %s", name, if (g$pass) "PASS" else "FAIL", g$p, g$n, if (ok) "as required" else "SAFEGUARD BROKEN")
  cat(line, "\n"); log <<- c(log, line)
}
report("unmodified fixed-page capture", gate(corpus, ref, app), TRUE)
# P1: one closed-form app value (first configuration, first fitted family, first fitted quantile at SHELF's parameters) x (1 + 1e-8)
i <- which(vapply(app$single, function(s) isFALSE(s$refused), TRUE))[1]
f <- names(app$single[[i]]$cond)[1]
a1 <- app; a1$single[[i]]$cond[[f]]$q[[1]] <- a1$single[[i]]$cond[[f]]$q[[1]] * (1 + 1e-8)
if (a1$single[[i]]$cond[[f]]$q[[1]] == app$single[[i]]$cond[[f]]$q[[1]]) stop("P1 perturbation had no effect")
report(sprintf("P1 app value x(1+1e-8): %s %s q(0.01)", app$single[[i]]$id, f), gate(corpus, ref, a1), FALSE)
# P2: one configuration dropped from the app capture
a2 <- app; dropped <- a2$single[[5]]$id; a2$single[[5]] <- NULL
report(sprintf("P2 configuration dropped from app capture: %s", dropped), gate(corpus, ref, a2), FALSE)
# P2b: one pool dropped
a3 <- app; dp <- a3$pools[[3]]$id; a3$pools[[3]] <- NULL
report(sprintf("P2b pool dropped from app capture: %s", substr(dp, 1, 40)), gate(corpus, ref, a3), FALSE)
# P3: one SHELF reference value x (1 + 1e-8)
r1 <- ref; j <- which(vapply(ref$single, function(s) isFALSE(s$refused), TRUE))[1]
r1$single[[j]]$families$normal$q[[1]] <- r1$single[[j]]$families$normal$q[[1]] * (1 + 1e-8)
if (r1$single[[j]]$families$normal$q[[1]] == ref$single[[j]]$families$normal$q[[1]]) stop("P3 perturbation had no effect")
report(sprintf("P3 reference value x(1+1e-8): %s normal q(0.01)", ref$single[[j]]$id), gate(corpus, r1, app), FALSE)
# P4: version pin
pv <- tryCatch({ PINNED$SHELF <- "1.12.0"; check_versions(c(R = "4.6.0", SHELF = "1.13.0", jsonlite = "2.0.0")); "accepted" }, error = function(e) "refused")
ok_all <- ok_all && pv == "refused"
line <- sprintf("%-62s %s -> %s", "P4 SHELF version different from the pin", pv, if (pv == "refused") "as required" else "SAFEGUARD BROKEN")
cat(line, "\n"); log <- c(log, line, if (ok_all) "SAFEGUARDS PASS" else "SAFEGUARDS FAIL")
cat(if (ok_all) "SAFEGUARDS PASS\n" else "SAFEGUARDS FAIL\n")
if (dir.exists("results") && isTRUE(nzchar(Sys.getenv("PRIORLAB_WRITE_LOG"))) || "--write-log" %in% commandArgs(TRUE)) writeLines(log, "results/test_safeguards.log")
quit(status = if (ok_all) 0 else 1, save = "no")
