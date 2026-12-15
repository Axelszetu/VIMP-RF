make_rsf_vimp_table <- function(rsf_model, ecg_vars) {
  horizon <- 5 * 365.25
  ohca_event <- 1L
  # The fitted forest retains the full cohort with the original model encodings.
  predictors <- rsf_model$xvar
  outcomes <- rsf_model$yvar
  validate_covars(ecg_vars, names(predictors), "ecg_vars")
  binary <- vapply(predictors[ecg_vars], function(x) all(x %in% 0:1), logical(1))
  if (!all(binary)) {
    stop("ATE requires complete 0/1 ECG indicators: ", paste(ecg_vars[!binary], collapse = ", "))
  }

  followup <- outcomes$study_time_num
  status <- outcomes$new_event
  observed_event <- followup <= horizon & status != 0L
  after_horizon <- followup > horizon
  ohca_by_horizon <- followup <= horizon & status == ohca_event

  # Use the same marginal Kaplan-Meier censoring model as the IPA analysis.
  # Both event types use G(T-); people followed past five years use G(5 years).
  Surv <- survival::Surv
  censoring <- prodlim::prodlim(Surv(study_time_num, new_event != 0L) ~ 1,
                               data = outcomes, reverse = TRUE)
  censoring_survival <- c(1, censoring$surv)
  survival_at_horizon <- censoring_survival[findInterval(horizon, censoring$time) + 1L]
  if (!any(after_horizon) || survival_at_horizon <= 0) {
    stop("The fitted cohort does not support a five-year IPCW Brier score.")
  }
  event_index <- findInterval(followup[observed_event], censoring$time, left.open = TRUE) + 1L
  weights <- numeric(nrow(outcomes))
  weights[observed_event] <- 1 / censoring_survival[event_index]
  weights[after_horizon] <- 1 / survival_at_horizon

  predict_ohca <- function(newdata) {
    as.vector(riskRegression::predictRisk(rsf_model, newdata = newdata, times = horizon,
                                          cause = ohca_event, perf.type = "none"))
  }
  brier_score <- function(risk) {
    mean(weights * (ohca_by_horizon - risk)^2)
  }

  original_risk <- predict_ohca(predictors)
  baseline_brier <- brier_score(original_risk)
  minimal_depth <- unname(get_minimal_depth_vimp(rsf_model)[ecg_vars])
  permutation_vimp <- numeric(length(ecg_vars))
  ATE <- numeric(length(ecg_vars))
  for (i in seq_along(ecg_vars)) {
    variable <- ecg_vars[i]
    observed <- predictors[[variable]]
    present <- observed == 1L
    permuted <- present[sample.int(length(present))]

    # Each row needs only its observed and flipped risks for both measures.
    predictors[[variable]][] <- as.integer(!present)
    flipped_risk <- predict_ohca(predictors)
    predictors[[variable]] <- observed

    permuted_risk <- ifelse(present == permuted, original_risk, flipped_risk)
    permutation_vimp[i] <- brier_score(permuted_risk) - baseline_brier
    risk_difference <- original_risk - flipped_risk
    ATE[i] <- mean(ifelse(present, risk_difference, -risk_difference))
  }

  if (any(!is.finite(c(permutation_vimp, minimal_depth, ATE)))) {
    stop("Cannot rank nonfinite ECG importance scores.")
  }

  # Keep signed contrasts in the table and rank by their absolute magnitude.
  data.frame(
    variable = ecg_vars,
    permutation_vimp = permutation_vimp,
    minimal_depth = minimal_depth,
    ATE = ATE,
    permutation_rank = rank(-permutation_vimp, ties.method = "average"),
    minimal_depth_rank = rank(minimal_depth, ties.method = "average"),
    ATE_rank = rank(-abs(ATE), ties.method = "average")
  )
}
