# Run from the project root: Rscript simulation-scripts/null-importance-correlation.R
library(randomForestSRC)
library(dplyr)
library(ggplot2)

for (helper in c("validate_covars", "fit_rf_model_bin", "get_perm_vimp",
                 "get_minimal_depth_vimp", "get_ATE_rf", "run_rf_repetitions")) {
  source(file.path("R", paste0(helper, ".R")))
}

source("R/run_null_importance_correlation.R")
set.seed(20261209)
sample_size <- 5000L
run_null_importance_correlation(
  target_correlations = c(0, 0.1, 0.2, 0.3),
  baseline_prevalence = 0.20,
  sample_size = sample_size,
  n_runs = 100L,
  mtry = 5L,
  nodesize = round(sqrt(sample_size)),
  output_dir = "Output"
)
