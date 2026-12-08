run_null_importance_correlation <- function(target_correlations, baseline_prevalence, sample_size, n_runs,
                                            output_dir, mtry, nodesize) {
  old_options <- options(rf.cores = 1L)
  on.exit(options(old_options))
  signal_prevalence <- 0.25
  baseline_risk <- 0.25
  signal_log_odds_ratio <- 2

  null_covars <- paste0("X", 2:5)
  covars <- c("X1", null_covars)

  # Baseline prevalence is P(Xj = 1 | X1 = 0). Solve for P(Xj = 1 | X1 = 1).
  population_correlation <- function(exposed_prevalence) {
    marginal_prevalence <- (1 - signal_prevalence) * baseline_prevalence +
      signal_prevalence * exposed_prevalence
    covariance <- signal_prevalence * (1 - signal_prevalence) *
      (exposed_prevalence - baseline_prevalence)
    covariance / sqrt(signal_prevalence * (1 - signal_prevalence) *
                        marginal_prevalence * (1 - marginal_prevalence))
  }

  exposed_prevalences <- vapply(target_correlations, function(rho) {
    uniroot(function(x) population_correlation(x) - rho,
            interval = c(baseline_prevalence, 1), tol = 1e-12)$root
  }, numeric(1))

  design <- data.frame(
    variable = null_covars,
    target_correlation = target_correlations,
    target_baseline_prevalence = baseline_prevalence,
    target_exposed_prevalence = exposed_prevalences,
    target_marginal_prevalence = (1 - signal_prevalence) * baseline_prevalence +
      signal_prevalence * exposed_prevalences
  )

  runs <- lapply(seq_len(n_runs), function(run) {
    signal <- rbinom(sample_size, size = 1, prob = signal_prevalence)
    risk <- plogis(qlogis(baseline_risk) + signal_log_odds_ratio * signal)
    data <- data.frame(Y = factor(rbinom(sample_size, 1, risk), levels = 0:1), X1 = signal)

    # Conditional on X1, draw each null independently of the others and of Y.
    for (j in seq_along(null_covars)) {
      prevalence <- ifelse(signal == 0, baseline_prevalence, exposed_prevalences[j])
      data[[null_covars[j]]] <- rbinom(sample_size, size = 1, prob = prevalence)
    }

    result <- run_rf_repetitions(data, k = 1L, ntree = 100L, mtry = mtry,
                                nodesize = nodesize, model_covars = covars)
    result$run <- run
    observed <- data.frame(
      design,
      observed_correlation = drop(cor(data[null_covars], signal)),
      observed_baseline_prevalence = colMeans(data[signal == 0, null_covars]),
      observed_exposed_prevalence = colMeans(data[signal == 1, null_covars]),
      observed_marginal_prevalence = colMeans(data[null_covars])
    )
    left_join(result, observed, by = "variable")
  })
  results <- bind_rows(runs)
  stopifnot(nrow(results) == n_runs * length(covars) * 3L,
            all(with(results, tapply(rank, list(run, measure), sum)) == 15))

  null_summary <- results |>
    filter(variable != "X1") |>
    summarise(
      n_runs = n(),
      mean_observed_correlation = mean(observed_correlation),
      mean_observed_baseline_prevalence = mean(observed_baseline_prevalence),
      mean_observed_exposed_prevalence = mean(observed_exposed_prevalence),
      mean_observed_marginal_prevalence = mean(observed_marginal_prevalence),
      mean_score = mean(score),
      score_mcse = sd(score) / sqrt(n()),
      mean_rank = mean(rank),
      rank_mcse = sd(rank) / sqrt(n()),
      .by = c(variable, measure, target_correlation, target_baseline_prevalence,
              target_exposed_prevalence, target_marginal_prevalence)
    ) |>
    arrange(measure, target_correlation)
  stopifnot(all(null_summary$n_runs == n_runs))

  plot_data <- bind_rows(
    transform(null_summary, metric = "Mean score", value = mean_score, mcse = score_mcse),
    transform(null_summary, metric = "Mean rank", value = mean_rank, mcse = rank_mcse)
  )
  plot_data$metric <- factor(plot_data$metric, levels = c("Mean score", "Mean rank"))
  plot_data$measure <- factor(plot_data$measure, levels = c("perm", "md", "ATE"),
                              labels = c("Permutation VIMP", "Minimal depth", "RF risk difference"))

  plot <- ggplot(plot_data, aes(target_correlation, value)) +
    geom_hline(data = data.frame(metric = "Mean rank"), aes(yintercept = 3.5),
               linetype = "dashed", colour = "grey45") +
    geom_line(colour = "#226A7E") +
    geom_errorbar(aes(ymin = value - 2 * mcse, ymax = value + 2 * mcse),
                  width = 0.008, colour = "#226A7E") +
    geom_point(size = 2.4, colour = "#226A7E") +
    facet_wrap(vars(metric, measure), ncol = 3, scales = "free_y") +
    scale_x_continuous(breaks = target_correlations) +
    labs(title = "Null predictor importance by correlation with the signal",
         x = "Target correlation with signal", y = NULL,
         subtitle = sprintf("Baseline prevalence when the signal is absent is %.0f%%",
                            100 * baseline_prevalence),
         caption = paste("Rank 1 is most important among the five predictors.",
                         "RF risk differences are ranked by absolute value.\n",
                         "Error bars extend two Monte Carlo standard errors from each mean.")) +
    theme_minimal(base_size = 12) +
    theme(panel.grid.minor = element_blank())

  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  csv <- file.path(output_dir, "null-importance-correlation.csv")
  png <- file.path(output_dir, "null-importance-correlation.png")
  write.csv(null_summary, csv, row.names = FALSE)
  ggsave(png, plot, width = 10, height = 6, dpi = 180, bg = "white")
  c(csv, png)
}
