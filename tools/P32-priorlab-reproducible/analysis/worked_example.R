# worked_example.R — numbers for the MYPAN worked example (paper Use case, Figures), from the archived reference and captures.
#   Rscript --no-environ analysis/worked_example.R [<R library>]      writes results/worked-example.json
args <- commandArgs(TRUE)
if (length(args)) .libPaths(c(args[1], .libPaths()))
suppressPackageStartupMessages(library(jsonlite))
corpus <- fromJSON("data/corpus.json", simplifyVector = FALSE)
ref <- fromJSON("data/reference.json", simplifyVector = FALSE)
fx <- fromJSON("results/app-fixed.json", simplifyVector = FALSE)
og <- fromJSON("results/app-original.json", simplifyVector = FALSE)
get <- function(lst, id) Filter(function(s) s$id == id, lst)[[1]]
num <- function(v) as.numeric(unlist(v))
out <- list()
for (id in c("G_MYPAN_pC", "G_MYPAN_pM")) {
  cfg <- get(corpus$single, id); r <- get(ref$single, id); a <- get(fx$single, id); o <- get(og$single, id)
  fq <- num(cfg$fq)
  ssq <- sapply(names(r$families), function(f) if (isTRUE(r$families[[f]]$fitted)) r$families[[f]]$ssq else NA)
  bp_r <- num(r$families$beta$params); bp_a <- num(a$families$beta$params)
  beta_mean <- function(p) p[1] / sum(p); beta_sd <- function(p) sqrt(p[1] * p[2] / (sum(p)^2 * (sum(p) + 1)))
  out[[id]] <- list(
    elicited_values = num(cfg$vals), elicited_probs = num(cfg$probs), limits = c(0, 1),
    shelf_best = r$best, app_best = a$best, ranking_by_ssq = names(sort(ssq)),
    ssq_shelf = as.list(ssq),
    beta_shelf = bp_r, beta_app = bp_a, beta_param_max_reldiff = max(abs(bp_a - bp_r) / pmax(1, abs(bp_r))),
    beta_mean_shelf = beta_mean(bp_r), beta_sd_shelf = beta_sd(bp_r), beta_mean_app = beta_mean(bp_a), beta_sd_app = beta_sd(bp_a),
    feedback_levels = fq, beta_q_shelf = num(r$families$beta$q), beta_q_app_own_fit = num(a$e2e$beta$q),
    original_page_representable = isTRUE(o$representable), original_page_note = "judgements at 0.05/0.25/0.75/0.95 cannot be entered: the original page has five fixed probabilities including the median")
}
# Published (Hampson et al. 2015/2014): p_C prior mean 0.63, SD 0.19; the equal-tailed check of the reported intervals:
m <- 0.63; s <- 0.19; k <- m * (1 - m) / s^2 - 1
out$published_check <- list(beta_from_published_mean_sd = c(m * k, (1 - m) * k),
                            its_quantiles_05_25_75_95 = qbeta(c(.05, .25, .75, .95), m * k, (1 - m) * k),
                            reported = c(0.30, 0.50, 0.78, 0.91))
write_json(out, "results/worked-example.json", auto_unbox = TRUE, pretty = TRUE, digits = I(10))
str(out, max.level = 2, give.attr = FALSE)
