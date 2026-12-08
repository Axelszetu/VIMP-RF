# Run Rscript simulation-scripts/null-importance-prevalence.R from the project root.
library(randomForestSRC)
library(dplyr)
library(ggplot2)

for (helper in c("validate_covars", "fit_rf_model_bin", "get_perm_vimp",
                 "get_minimal_depth_vimp", "get_ATE_rf", "run_rf_repetitions")) {
  source(file.path("R", paste0(helper, ".R")))
}

source("R/run_null_importance_prevalence.R")
set.seed(20261208)
sample_size <- 5000L
run_null_importance_prevalence(
  null_prevalence = c(X2 = 0.01, X3 = 0.05, X4 = 0.20, X5 = 0.50),
  sample_size = sample_size,
  n_runs = 100L,
  mtry = 5L,
  nodesize = round(sqrt(sample_size)),
  output_dir = "Output"
)
