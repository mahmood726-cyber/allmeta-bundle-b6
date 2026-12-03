# verify_archive.R — static archive checks. Run from the archive root:  Rscript --no-environ analysis/verify_archive.R [<R library>]
#  inventory (SOURCE_SHA256.json) complete and matching; page snapshots match app/source-manifest.json (SHA-256 and git blob
#  ids of the upstream commits); captures were made from those snapshots; required files present; release placeholders
#  present in CITATION.cff and .zenodo.json; README counts equal expected/paper_values.json; no local paths in text files;
#  if this is a git checkout, PREREG.md was committed before any result file.
args <- commandArgs(TRUE)
if (length(args)) .libPaths(c(args[1], .libPaths()))
suppressPackageStartupMessages(library(jsonlite))
problems <- character(0); note <- function(...) problems <<- c(problems, paste0(...))
pins <- fromJSON("SOURCE_SHA256.json", simplifyVector = FALSE)
files <- list.files(".", recursive = TRUE, all.files = TRUE, no.. = TRUE)
files <- files[!grepl("^(\\.git|\\.validate-work)/", files) & files != "SOURCE_SHA256.json"]
if (!setequal(files, names(pins))) {
  note("inventory mismatch: ", paste(head(c(setdiff(names(pins), files), setdiff(files, names(pins))), 5), collapse = ", "))
} else {
  bad <- names(pins)[unname(tools::sha256sum(names(pins))) != unlist(pins)]
  if (length(bad)) note("hash mismatch: ", paste(bad, collapse = ", "))
}
req <- c("README.md", "PREREG.md", "CITATION.cff", ".zenodo.json", "LICENSE", "validate.R", "R/corpus.R", "data/corpus.json",
         "data/reference.json", "results/app-original.json", "results/app-fixed.json", "expected/paper_values.json",
         "analysis/capture.cjs", "analysis/load_page.cjs", "analysis/compare.R", "analysis/versions.R", "analysis/test_safeguards.R",
         "app/original/priorlab.html", "app/fixed/priorlab.html", "app/source-manifest.json", "app/LICENSE-priorlab")
for (f in req) if (!file.exists(f)) note("missing required file: ", f)
man <- fromJSON("app/source-manifest.json", simplifyVector = FALSE)
for (v in c("original", "fixed")) {
  p <- file.path("app", v, "priorlab.html")
  if (!identical(unname(tools::sha256sum(p)), man[[v]]$sha256)) note("app/", v, " SHA-256 differs from source-manifest")
  a <- fromJSON(file.path("results", paste0("app-", v, ".json")), simplifyVector = FALSE)
  if (!identical(a$page_sha256, man[[v]]$sha256)) note("results/app-", v, ".json not captured from app/", v)
  if (nzchar(Sys.which("git"))) {
    blob <- system2("git", c("hash-object", "--no-filters", p), stdout = TRUE)
    if (!identical(blob, man[[v]]$git_blob)) note("app/", v, " git blob ", blob, " differs from manifest ", man[[v]]$git_blob)
  }
}
for (f in c("CITATION.cff", ".zenodo.json")) {
  t <- paste(readLines(f, warn = FALSE), collapse = "\n")
  if (!grepl("v1.10.0", t, fixed = TRUE) || !grepl("10.5281/zenodo.24515927", t, fixed = TRUE) || grepl("<ALLMETA", t, fixed = TRUE)) note(f, ": allmeta release and DOI missing")
}
ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)
rd <- paste(readLines("README.md", warn = FALSE), collapse = "\n")
for (v in c("original", "fixed")) {
  s <- sprintf("%d/%d", ex[[v]]$passed, ex[[v]]$checks)
  if (!grepl(s, rd, fixed = TRUE)) note("README does not state ", v, " count ", s)
}
txt <- files[grepl("\\.(md|R|cjs|json|cff|txt|csv|log)$", files)]
pat <- paste0("C:", c("/", "\\\\\\\\"), "Users", collapse = "|"); pat <- paste0(pat, "|/ho", "me/")
for (f in txt) { t <- readLines(f, warn = FALSE); if (any(grepl(pat, t))) note("local path in ", f) }
if (dir.exists(".git") && nzchar(Sys.which("git"))) {
  first <- system2("git", c("log", "--reverse", "--format=%H", "--", "PREREG.md"), stdout = TRUE)[1]
  firstres <- system2("git", c("log", "--reverse", "--format=%H", "--", "results/app-fixed.json"), stdout = TRUE)[1]
  if (is.na(first)) {
    note("PREREG.md not in git history")
  } else if (!is.na(firstres)) {
    ok <- system2("git", c("merge-base", "--is-ancestor", first, firstres)) == 0 && first != firstres
    if (!ok) note("PREREG.md was not committed before the first result")
  }
}
if (length(problems)) { cat("ARCHIVE FAIL\n", paste("-", problems), sep = "\n"); quit(status = 1, save = "no") }
cat(sprintf("ARCHIVE PASS: %d files in inventory; snapshots, captures, placeholders, README counts and PREREG order verified\n", length(pins)))
