# 04 - Predict risk for one patient (R version of predict.py)
library(lightgbm)

lgbm <- lgb.load("models/sepsis_lgbm.txt")
s    <- readRDS("models/sepsis_model_settings.rds")

vital_cols <- c("heart_rate", "temperature", "oxygen_saturation", "respiratory_rate", "blood_pressure")
lab_cols   <- c("white_cell_count", "crp", "lactate", "creatinine", "platelet_count")

predict_patient <- function(p) {
  missing <- c()
  for (k in c("age", "gender", "comorbidity_count")) if (is.null(p[[k]])) missing <- c(missing, k)
  
  row <- as.list(s$medians)                     # start from training medians
  row$age <- if (is.null(p$age)) 60 else p$age
  g <- tolower(if (is.null(p$gender)) "male" else p$gender)
  row$gender_Male <- as.numeric(g == "male")
  row$gender_Other.Not.specified <- as.numeric(g %in% c("other", "other/not specified"))
  row$comorbidity_count <- if (is.null(p$comorbidity_count)) 0 else p$comorbidity_count
  
  for (col in vital_cols) {
    vals <- if (!is.null(p$vitals) && col %in% names(p$vitals)) na.omit(p$vitals[[col]]) else numeric(0)
    if (length(vals) == 0) { missing <- c(missing, col); next }
    row[[paste0(col, "_mean")]] <- mean(vals)
    row[[paste0(col, "_min")]]  <- min(vals)
    row[[paste0(col, "_max")]]  <- max(vals)
    row[[paste0(col, "_std")]]  <- if (length(vals) > 1) sd(vals) else 0
    row[[paste0(col, "_last")]] <- tail(vals, 1)
    row[[paste0(col, "_rate_per_hr")]] <- 0
  }
  for (col in lab_cols) {
    vals <- if (!is.null(p$labs) && col %in% names(p$labs)) na.omit(p$labs[[col]]) else numeric(0)
    if (length(vals) == 0) { missing <- c(missing, col); next }
    row[[paste0(col, "_mean")]] <- mean(vals)
    row[[paste0(col, "_last")]] <- tail(vals, 1)
  }
  
  x <- matrix(unlist(row[s$feature_names]), nrow = 1, dimnames = list(NULL, s$feature_names))
  score <- predict(lgbm, x)
  
  category <- if (score >= 0.80) "High" else if (score >= 0.35) "Medium" else "Low"
  
  drivers <- c()
  if (row$age > 60 && !("age" %in% missing)) drivers <- c(drivers, sprintf("Older Age (%.0f years) - strongest factor in the model", row$age))
  if (row$heart_rate_last > 90) drivers <- c(drivers, sprintf("Elevated Heart Rate (%.1f bpm)", row$heart_rate_last))
  if (row$temperature_last > 38) drivers <- c(drivers, sprintf("Fever / High Temp (%.1f C)", row$temperature_last))
  if (row$temperature_last < 36) drivers <- c(drivers, sprintf("Hypothermia / Low Temp (%.1f C)", row$temperature_last))
  if (row$oxygen_saturation_last < 95) drivers <- c(drivers, sprintf("Low Oxygen Saturation (%.1f%%)", row$oxygen_saturation_last))
  if (row$respiratory_rate_last > 20) drivers <- c(drivers, sprintf("Tachypnea / High Resp Rate (%.1f /min)", row$respiratory_rate_last))
  if (row$lactate_last > 2) drivers <- c(drivers, sprintf("Elevated Serum Lactate (%.2f mmol/L)", row$lactate_last))
  if (row$crp_last > 20) drivers <- c(drivers, sprintf("Elevated CRP Inflammatory Marker (%.1f mg/L)", row$crp_last))
  if (length(drivers) == 0) drivers <- "All vital signs and laboratory markers within expected reference ranges."
  
  list(patient_id        = p$patient_id,
       sepsis_risk_score = round(score, 4),
       risk_category     = category,
       prediction_window = "6-12 hours",
       calculated_at     = format(Sys.time(), "%Y-%m-%dT%H:%M:%S"),
       model_version     = s$model_version,
       input_data_status = list(status = if (length(missing) == 0) "Complete" else "Incomplete - missing values filled with training medians",
                                missing_inputs = missing),
       key_risk_factors  = drivers)
}

# Same sample patient as predict.py
sample_patient <- list(
  patient_id = 999, age = 68, gender = "Male", comorbidity_count = 2,
  vitals = data.frame(heart_rate = 80, temperature = 36.5, oxygen_saturation = 93,
                      respiratory_rate = 16, blood_pressure = 95),
  labs   = data.frame(white_cell_count = 14.2, crp = 85, lactate = 3.1,
                      creatinine = 1.8, platelet_count = 140))

str(predict_patient(sample_patient))
