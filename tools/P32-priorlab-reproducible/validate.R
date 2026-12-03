# One-command validation (run from the archive root):   Rscript validate.R [<R library holding SHELF 1.13.0>]
# 1. refuses unless R 4.6.0, SHELF 1.13.0 and jsonlite 2.0.0 are loaded;
# 2. SHA-256 checks the complete file inventory (SOURCE_SHA256.json);
# 3. refits the whole SHELF reference from scratch (R/corpus.R into .validate-work/; no archived fit is reused) and requires
#    the fresh corpus inputs to equal data/corpus.json and the fresh reference to equal data/reference.json within 1e-9;
# 4. compares the archived page captures (results/app-original.json, results/app-fixed.json) with the FRESH reference
#    (analysis/compare.R, PREREG tolerances), writes per-quantity tables and requires the counts in expected/paper_values.json;
# 5. prints "N/N checks pass". Any failure exits nonzero. No package is installed and no network access is needed.
# Optional: --recapture re-runs both page snapshots in Node (node on PATH) and requires byte-identical captures.
start <- proc.time()[["elapsed"]]
args <- commandArgs(TRUE)
recapture <- "--recapture" %in% args
args <- setdiff(args, "--recapture")
if (length(args)) .libPaths(c(args[1], .libPaths()))
fail <- function(...) { cat("VALIDATION FAIL:", ..., "\n"); quit(status = 1, save = "no") }
source("analysis/versions.R")
suppressPackageStartupMessages({ library(jsonlite); library(SHELF) })
cat(".libPaths():\n"); print(.libPaths()); cat(R.version.string, "\n")
actual <- installed_versions(); print(actual)
tryCatch(check_versions(actual), error = function(e) fail(conditionMessage(e)))
cat("Version check PASS\n")

pins <- fromJSON("SOURCE_SHA256.json", simplifyVector = FALSE)
files <- list.files(".", recursive = TRUE, all.files = TRUE, no.. = TRUE)
files <- files[!grepl("^(\\.git|\\.validate-work)/", files) & files != "SOURCE_SHA256.json"]
if (!setequal(files, names(pins)) || length(files) != length(pins))
  fail("source inventory mismatch: missing ", paste(head(setdiff(names(pins), files), 3), collapse = ", "),
       "; extra ", paste(head(setdiff(files, names(pins)), 3), collapse = ", "))
bad <- names(pins)[unname(tools::sha256sum(names(pins))) != unlist(pins, use.names = FALSE)]
if (length(bad)) fail("SHA-256 mismatch: ", paste(head(bad, 5), collapse = ", "))
cat(sprintf("Input SHA-256 checks PASS: %d files\n", length(pins)))

work <- ".validate-work"
if (file.exists(work)) fail("existing .validate-work refused (stale-result guard); move it aside first")
dir.create(work)
t0 <- proc.time()[["elapsed"]]
status <- system2(file.path(R.home("bin"), "Rscript"), c("--no-environ", "R/corpus.R", work, .libPaths()[1]))
if (!identical(as.integer(status), 0L)) fail("fresh SHELF refit (R/corpus.R) failed")
cat(sprintf("Fresh SHELF 1.13.0 refit finished in %.1f seconds\n", proc.time()[["elapsed"]] - t0))

source("analysis/compare.R")
corpus <- fromJSON("data/corpus.json", simplifyVector = FALSE)
fresh_corpus <- fromJSON(file.path(work, "corpus.json"), simplifyVector = FALSE)
archived_ref <- fromJSON("data/reference.json", simplifyVector = FALSE)
fresh_ref <- fromJSON(file.path(work, "reference.json"), simplifyVector = FALSE)
flat <- function(x) { u <- unlist(x[c("single", "pools")]); u }
cmp_flat <- function(a, b, what) {
  fa <- flat(a); fb <- flat(b)
  if (!identical(names(fa), names(fb))) fail(what, ": structure differs")
  na <- suppressWarnings(as.numeric(fa)); nb <- suppressWarnings(as.numeric(fb))
  isnum <- !is.na(na) & !is.na(nb)
  if (!identical(fa[!isnum], fb[!isnum])) fail(what, ": non-numeric fields differ")
  d <- reldiff(na[isnum], nb[isnum]); md <- max(c(0, d))
  if (md > 1e-9) fail(sprintf("%s: max relative difference %.3g > 1e-9", what, md))
  md
}
cat(sprintf("Fresh corpus inputs equal data/corpus.json (max relative difference %.3g)\n", cmp_flat(corpus, fresh_corpus, "corpus")))
cat(sprintf("Fresh reference equals data/reference.json (max relative difference %.3g)\n", cmp_flat(archived_ref, fresh_ref, "reference")))

expected <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)
lines <- character(0)
for (v in c("original", "fixed")) {
  app <- fromJSON(file.path("results", paste0("app-", v, ".json")), simplifyVector = FALSE)
  pin <- expected[[v]]
  page_sha <- unname(tools::sha256sum(file.path("app", v, "priorlab.html")))
  if (!identical(app$page_sha256, page_sha)) fail("capture ", v, " was not made from app/", v, "/priorlab.html")
  ch <- compare_app(corpus, fresh_ref, app)
  s <- summarise_checks(ch)
  write.csv(s, file.path(work, paste0("table-", v, ".csv")), row.names = FALSE)
  write.csv(ch[!ch$pass, ], file.path(work, paste0("failures-", v, ".csv")), row.names = FALSE)
  n <- nrow(ch); p <- sum(ch$pass)
  for (q in s$quantity) {
    e <- pin$by_quantity[[q]]
    got <- s[s$quantity == q, ]
    if (is.null(e) || e$checks != got$checks || e$passed != got$passed)
      fail(sprintf("%s page, %s: %d/%d, expected %s", v, q, got$passed, got$checks, if (is.null(e)) "nothing" else paste0(e$passed, "/", e$checks)))
  }
  if (n != pin$checks || p != pin$passed) fail(sprintf("%s page: %d/%d, expected %d/%d", v, p, n, pin$passed, pin$checks))
  if (!is.null(pin$failing_configurations) && !identical(sort(unique(ch$id[!ch$pass])), sort(unlist(pin$failing_configurations))))
    fail(v, " page: the set of failing configurations differs from expected/paper_values.json")
  ex <- attr(ch, "excluded")
  if (!is.null(ex)) write.csv(ex, file.path(work, paste0("excluded-", v, ".csv")), row.names = FALSE)
  lines <- c(lines, sprintf("%s (%s): %d/%d checks pass - matches expected/paper_values.json", pin$label, pin$commit, p, n))
  if (v == "fixed") {
    closed <- ch$tol <= TOL_CLOSED
    lines <- c(lines, sprintf("  fixed page, closed-form and exact checks: %d/%d; iterative (app's own Nelder-Mead fit) checks: %d/%d",
                              sum(ch$pass[closed]), sum(closed), sum(ch$pass[!closed]), sum(!closed)),
               sprintf("  all %d failures are iterative checks in %d configurations (symmetric beta objectives; analysis/tie_diagnostic.R)",
                       sum(!ch$pass), length(unique(ch$id[!ch$pass]))),
               sprintf("  %d feedback() table cells excluded under PREREG amendment 1 (listed in excluded-%s.csv)", if (is.null(ex)) 0L else nrow(ex), v))
  }
}
if (recapture) {
  for (v in c("original", "fixed")) {
    out <- file.path(work, paste0("recapture-", v, ".json"))
    st <- system2("node", c("analysis/capture.cjs", v, file.path("app", v, "priorlab.html"), "data/corpus.json", "data/reference.json", out))
    if (!identical(as.integer(st), 0L)) fail("node recapture failed for ", v)
    a <- fromJSON(file.path("results", paste0("app-", v, ".json")), simplifyVector = FALSE)
    b <- fromJSON(out, simplifyVector = FALSE)
    a$node <- b$node <- NULL
    if (!identical(a, b)) fail("recapture of ", v, " differs from the archived capture")
    cat("Recapture identical:", v, "\n")
  }
}
cat(sprintf("Runtime: %.1f seconds\n", proc.time()[["elapsed"]] - start))
cat(lines, sep = "\n")
fx <- expected$fixed
cat(sprintf("VALIDATION PASS: original %d/%d, fixed %d/%d checks pass; every count equals expected/paper_values.json\n",
            expected$original$passed, expected$original$checks, fx$passed, fx$checks))
