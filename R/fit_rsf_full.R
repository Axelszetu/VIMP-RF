fit_rsf_full <- function(data, covars) {
  data <- as.data.frame(data)[c("study_time_num", "new_event", covars)]
  data$ecg_age <- cut(
    data$ecg_age, breaks = c(-Inf, 40, 50, 60, 70, 80, Inf),
    labels = c("<40", "40-49", "50-59", "60-69", "70-79", "80+"),
    right = FALSE, ordered_result = TRUE
  )
  data$new_event <- match(data$new_event, c("0", "1", "2")) - 1L
  if (anyNA(data) || !all(c(1L, 2L) %in% data$new_event)) {
    stop("Full-cohort fitting requires complete model data and both event types (1 and 2).")
  }

  Surv <- survival::Surv
  fit_formula <- reformulate(covars, response = "Surv(study_time_num, new_event)")
  randomForestSRC::rfsrc(
    formula = fit_formula, data = data, ntree = 50L, mtry = ceiling(length(covars)/2),
    nodesize = round(sqrt(nrow(data))), ntime = c(0, 1826.25),
    save.memory = TRUE, forest = TRUE
  )
}
