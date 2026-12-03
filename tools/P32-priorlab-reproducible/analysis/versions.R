# Pinned versions (fail-closed). validate.R refuses to run on any difference.
PINNED <- list(R = "4.6.0", SHELF = "1.13.0", jsonlite = "2.0.0")
installed_versions <- function() {
  c(R = paste(R.version$major, R.version$minor, sep = "."),
    SHELF = tryCatch(as.character(packageVersion("SHELF")), error = function(e) NA_character_),
    jsonlite = tryCatch(as.character(packageVersion("jsonlite")), error = function(e) NA_character_))
}
check_versions <- function(actual) {
  for (k in names(PINNED)) if (!identical(unname(actual[[k]]), PINNED[[k]]))
    stop(sprintf("Version check FAIL: %s is %s, pinned %s", k, actual[[k]], PINNED[[k]]))
  invisible(TRUE)
}
