get_rsf_IPA <- function(data, covars, settings){
  outcome <- c("study_time_num", "new_event")
  validate_covars(covars, setdiff(names(data), outcome))

  # Match the CSC outcome codes, including when new_event is a factor.
  event <- match(data$new_event, c("0", "1", "2")) - 1L
  if (anyNA(event)) {
    stop("new_event must code censoring as 0, OHCA as 1, and the competing event as 2.")
  }
  data$new_event <- event

  midpoint <- nrow(data) %/% 2L
  train <- data[seq_len(midpoint), ]
  test <- data[seq.int(midpoint + 1L, nrow(data)), ]
  if (!all(c(1L, 2L) %in% train$new_event)) {
    stop("Both OHCA and the competing event must be observed in the training data.")
  }

  Surv <- survival::Surv
  Hist <- prodlim::Hist
  fit_formula <- reformulate(covars, response = "Surv(study_time_num, new_event)")
  rsf_model <- randomForestSRC::rfsrc(
    formula = fit_formula,
    data = train,
    mtry = settings[[1]],
    nodesize = settings[[2]],
    ntree = settings[[3]],
    ntime = c(0, 1826.25)
  )

  riskRegression::Score(
    list(rsf_model),
    data = test,
    formula = Hist(study_time_num, new_event) ~ 1,
    cause = 1,
    times = 1826.25,
    summary = "IPA",
    metrics = "brier",
    contrasts = FALSE,
    se.fit = FALSE
  )
}
