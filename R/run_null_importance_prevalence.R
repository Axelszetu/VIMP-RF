run_null_importance_prevalence <- function(null_prevalence, sample_size, n_runs,
                                           output_dir, mtry, nodesize) {
  old_options <- options(rf.cores = 1L)
  on.exit(options(old_options))
  signal_prevalence <- 0.25
  baseline_risk <- 0.25
  signal_log_odds_ratio <- 2
  covars <- c("X1", names(null_prevalence))

  runs <- lapply(seq_len(n_runs), function(run) {
    # Draw all five predictors independently. Only X1 enters the outcome model.
    signal <- rbinom(sample_size, 1, signal_prevalence)
    risk <- plogis(qlogis(baseline_risk) + signal_log_odds_ratio * signal)
    data <- data.frame(
      Y = factor(rbinom(sample_size, 1, risk), levels = 0:1),
      X1 = signal,
      lapply(null_prevalence, function(p) rbinom(sample_size, 1, p))
    )

    result <- run_rf_repetitions(data, k = 1L, ntree = 100L, mtry = mtry,
                                nodesize = nodesize, model_covars = covars)
    result$run <- run
    result$target_prevalence <- unname(null_prevalence[result$variable])
    result$observed_prevalence <- unname(colMeans(data[covars])[result$variable])
    result
  })
  results <- bind_rows(runs)
  stopifnot(nrow(results) == n_runs * length(covars) * 3L,
            all(with(results, tapply(rank, list(run, measure), sum)) == 15))

  null_summary <- results |>
    filter(variable != "X1") |>
    summarise(
      n_runs = n(),
      mean_observed_prevalence = mean(observed_prevalence),
      mean_score = mean(score),
      score_mcse = sd(score) / sqrt(n()),
      mean_rank = mean(rank),
      rank_mcse = sd(rank) / sqrt(n()),
      .by = c(variable, target_prevalence, measure)
    ) |>
    arrange(measure, target_prevalence)

  plot_data <- bind_rows(
    transform(null_summary, metric = "Mean score", value = mean_score, mcse = score_mcse),
    transform(null_summary, metric = "Mean rank", value = mean_rank, mcse = rank_mcse)
  )
  plot_data$metric <- factor(plot_data$metric, levels = c("Mean score", "Mean rank"))
  plot_data$measure <- factor(plot_data$measure, levels = c("perm", "md", "ATE"),
                              labels = c("Permutation VIMP", "Minimal depth", "RF risk difference"))

  plot <- ggplot(plot_data, aes(target_prevalence, value)) +
    geom_hline(data = data.frame(metric = "Mean rank"), aes(yintercept = 3.5),
               linetype = "dashed", colour = "grey45") +
    geom_line(colour = "#226A7E") +
    geom_errorbar(aes(ymin = value - 2 * mcse, ymax = value + 2 * mcse),
                  width = 0.008, colour = "#226A7E") +
    geom_point(size = 2.4, colour = "#226A7E") +
    facet_wrap(vars(metric, measure), ncol = 3, scales = "free_y") +
    scale_x_continuous(breaks = null_prevalence, labels = scales::label_percent()) +
    labs(title = "Null predictor importance by prevalence",
         x = "Target null predictor prevalence", y = NULL,
         caption = paste0("Rank 1 is most important among the five predictors. ",
                          "RF risk differences are ranked by absolute value.\n",
                          "Error bars extend two Monte Carlo standard errors from each mean.")) +
    theme_minimal(base_size = 12) +
    theme(panel.grid.minor = element_blank(), axis.text.x = element_text(size = 10))

  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  csv <- file.path(output_dir, "null-importance-prevalence.csv")
  png <- file.path(output_dir, "null-importance-prevalence.png")
  write.csv(null_summary, csv, row.names = FALSE)
  ggsave(png, plot, width = 10, height = 6, dpi = 180, bg = "white")
  c(csv, png)
}
