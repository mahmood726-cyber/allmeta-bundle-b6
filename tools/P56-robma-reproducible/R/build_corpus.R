# Builds corpus/corpus.json: synthetic datasets with known truth + edge cases + parse/refusal probes.
# Values are rounded to 4 decimals so the page and R read the same decimal strings.
suppressPackageStartupMessages(library(jsonlite))
RNGkind("Mersenne-Twister", "Inversion", "Rejection")
gen <- function(id, mu, tau, k, bias, seed) {
  set.seed(seed)
  y <- se <- numeric(0); drawn <- 0L
  while (length(y) < k) {
    n <- sample(20:150, 1); s <- sqrt(2 / n); th <- rnorm(1, mu, tau); yy <- rnorm(1, th, s); drawn <- drawn + 1L
    keep <- if (bias == "none") TRUE else (yy / s > qnorm(0.975)) || (runif(1) < 0.2)
    if (keep) { y <- c(y, yy); se <- c(se, s) }
  }
  list(id = id, kind = "synthetic", truth = list(mu = mu, tau = tau, bias = bias, k = k, seed = seed, drawn = drawn),
       yi = round(y, 4), sei = round(se, 4))
}
ds <- list(); i <- 0L
for (mu in c(0, 0.3)) for (bias in c("none", "selection")) for (k in c(5L, 10L, 30L)) {
  i <- i + 1L
  ds[[length(ds) + 1]] <- gen(sprintf("S%02d_mu%s_%s_k%d", i, mu, bias, k), mu, 0.1, k, bias, 56000L + i)
}
edge <- function(id, yi, sei, note) list(id = id, kind = "edge", note = note, yi = round(yi, 4), sei = round(sei, 4))
set.seed(56101); y3 <- rnorm(30, 0.2, sqrt(0.05^2 + 0.1^2))
set.seed(56102); n9 <- sample(20:150, 100, TRUE); s9 <- sqrt(2 / n9); y9 <- rnorm(100, rnorm(100, 0.2, 0.1), s9)
set.seed(56103); s10 <- sqrt(2 / sample(20:150, 10, TRUE)); y10 <- rnorm(10, rnorm(10, 0.3, 1), s10)
s6 <- ds[[11]]
ds <- c(ds, list(
  edge("E01_k2", c(0.2, 0.5), c(0.2, 0.3), "k = 2"),
  edge("E02_identical", rep(0.3, 5), rep(0.2, 5), "all estimates identical"),
  edge("E03_precise_k30", y3, rep(0.05, 30), "30 precise studies (SE 0.05)"),
  edge("E04_strong", c(1.42, 1.55, 1.61, 1.38, 1.50, 1.47, 1.58, 1.44, 1.52, 1.49), rep(0.1, 10), "large effect, small SE"),
  edge("E05_vague", c(0.5, -0.3, 1.2, 0.1, 0.8), rep(5, 5), "very imprecise studies (SE 5)"),
  edge("E06_negative", -s6$yi, s6$sei, "sign-flipped copy of S11"),
  edge("E07_builtin", c(.10, .30, .50, .20, .90, .40, 1.10, .05), c(.20, .25, .18, .30, .22, .28, .35, .15), "the page's built-in example"),
  edge("E08_one_precise", c(0.25, 0.4, 0.1, 0.3, 0.5, 0.22), c(0.2, 0.25, 0.3, 0.2, 0.25, 0.005), "one study with SE 0.005"),
  edge("E09_k100", y9, s9, "k = 100, typical SMD standard errors"),
  edge("E10_large_tau", y10, s10, "true tau = 1")
))
probes <- list(
  list(id = "R01_k1", kind = "refusal", text = "Only, 0.3, 0.2", expect = "Enter at least 2 studies."),
  list(id = "R02_empty", kind = "refusal", text = "", expect = "Enter at least 2 studies."),
  list(id = "P01_parse", kind = "parse",
       text = paste("# comment line", "Smith, 2001, 0.2, 0.1", "", "Bad SE, 0.3, 0", "Neg SE, 0.3, -0.1", "Text, abc, 0.2",
                    "Two fields, 0.3", "Jones, 0.4, 0.15", "  Lee , 0.1 , 0.2  ", sep = "\n"),
       yi = c(0.2, 0.4, 0.1), sei = c(0.1, 0.15, 0.2))
)
dir.create("corpus", showWarnings = FALSE)
writeLines(toJSON(list(datasets = ds, probes = probes), auto_unbox = TRUE, pretty = TRUE, digits = NA), "corpus/corpus.json")
cat("corpus:", length(ds), "datasets,", length(probes), "probes\n")
