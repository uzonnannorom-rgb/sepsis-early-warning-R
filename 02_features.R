# 02 - Features
library(tidyverse)
library(dplyr)
library(tidyr)

patients <- read_csv("data/processed/patients_clean.csv", show_col_types = FALSE)
vitals   <- read_csv("data/processed/vital_signs_clean.csv", show_col_types = FALSE)
labs     <- read_csv("data/processed/laboratory_results_clean.csv", show_col_types = FALSE)
outcomes <- read_csv("data/processed/sepsis_outcomes_clean.csv", show_col_types = FALSE)

vital_cols <- c("heart_rate", "temperature", "oxygen_saturation", "respiratory_rate", "blood_pressure")

# Prediction time: 9h before diagnosis (sepsis), random 40-90% of stay (others)
stay <- vitals %>%
  group_by(patient_id) %>%
  summarise(first_time = min(timestamp), last_time = max(timestamp))

set.seed(7)
pred <- outcomes %>%
  select(patient_id, sepsis_event, diagnosis_time) %>%
  left_join(stay, by = "patient_id") %>%
  mutate(span_h   = pmax(as.numeric(difftime(last_time, first_time, units = "hours")), 1),
         offset_h = runif(n(), 0.4, 0.9) * span_h,
         prediction_time = if_else(sepsis_event,
                                   diagnosis_time - 9 * 3600,
                                   first_time + offset_h * 3600))




# Vital window: last 6 hours; if empty, use the last reading before prediction time
vw <- vitals %>%
  inner_join(select(pred, patient_id, prediction_time), by = "patient_id") %>%
  filter(timestamp <= prediction_time) %>%
  arrange(patient_id, timestamp) %>%
  group_by(patient_id) %>%
  mutate(in_win = timestamp >= prediction_time - 6 * 3600) %>%
  filter(in_win | (!any(in_win) & row_number() == n())) %>%
  ungroup()

vital_feats <- vw %>%
  group_by(patient_id) %>%
  summarise(across(all_of(vital_cols), list(
    mean = ~ mean(.x),
    min  = ~ min(.x),
    max  = ~ max(.x),
    std  = ~ if (length(.x) > 1) sd(.x) else 0,
    last = ~ last(.x),
    rate_per_hr = ~ {
      h <- as.numeric(difftime(max(timestamp), min(timestamp), units = "hours"))
      if (length(.x) > 1 && h > 0) (last(.x) - first(.x)) / h else 0
    }
  ), .names = "{.col}_{.fn}"))

dim(vital_feats) 




# Lab features: 24-hour window; if empty, use the last result before prediction time
lab_cols <- c("white_cell_count", "crp", "lactate", "creatinine", "platelet_count")

lw <- labs %>%
  inner_join(select(pred, patient_id, prediction_time), by = "patient_id") %>%
  filter(timestamp <= prediction_time) %>%
  arrange(patient_id, timestamp) %>%
  group_by(patient_id) %>%
  mutate(in_win = timestamp >= prediction_time - 24 * 3600) %>%
  filter(in_win | (!any(in_win) & row_number() == n())) %>%
  ungroup()

lab_feats <- lw %>%
  group_by(patient_id) %>%
  summarise(across(all_of(lab_cols), list(
    mean = ~ mean(.x),
    last = ~ last(.x)
  ), .names = "{.col}_{.fn}"))

dim(lab_feats)





# Patient features: age, number of conditions, gender
static <- patients %>%
  transmute(patient_id, age,
            comorbidity_count = if_else(is.na(medical_conditions) | medical_conditions == "None reported",
                                        0L, as.integer(lengths(strsplit(medical_conditions, ",")))),
            gender_Male = as.integer(gender == "Male"),
            `gender_Other/Not specified` = as.integer(gender == "Other/Not specified"))

# Combine, fill gaps with the median, save
features <- static %>%
  left_join(vital_feats, by = "patient_id") %>%
  left_join(lab_feats, by = "patient_id") %>%
  left_join(select(outcomes, patient_id, sepsis_event), by = "patient_id") %>%
  mutate(across(-c(patient_id, sepsis_event), ~ replace_na(.x, median(.x, na.rm = TRUE))),
         sepsis_event = as.integer(sepsis_event))

dim(features); sum(is.na(features))
write_csv(features, "data/processed/sepsis_features.csv")
