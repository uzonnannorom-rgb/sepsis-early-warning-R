# 01 - Load the data
library(tidyverse)
library(dplyr)
library(tidyr)

patients <- read_csv("data/raw/patients.csv")
vitals   <- read_csv("data/raw/vital_signs.csv")
labs     <- read_csv("data/raw/laboratory_results.csv")
history  <- read_csv("data/raw/clinical_history.csv")
outcomes <- read_csv("data/raw/sepsis_outcomes.csv")

dim(patients); dim(vitals); dim(labs); dim(history); dim(outcomes)


# 02 - Data quality checks
colSums(is.na(vitals))                          # missing values in vitals
colSums(is.na(labs))                            # missing values in labs
sum(duplicated(vitals)); sum(duplicated(labs))  # duplicate rows
sum(!vitals$patient_id %in% patients$patient_id) # vitals with unknown patient
sum(!labs$patient_id %in% patients$patient_id)   # labs with unknown patient
table(outcomes$sepsis_event)                    # sepsis vs no sepsis


# 03 - Fill missing values
vital_cols <- c("heart_rate", "temperature", "oxygen_saturation", "respiratory_rate", "blood_pressure")
lab_cols   <- c("white_cell_count", "crp", "lactate", "creatinine", "platelet_count")

vitals <- vitals %>%
  arrange(patient_id, timestamp) %>%
  group_by(patient_id) %>%
  fill(all_of(vital_cols), .direction = "down") %>%
  ungroup() %>%
  mutate(across(all_of(vital_cols), ~ replace_na(.x, median(.x, na.rm = TRUE))))

labs <- labs %>%
  arrange(patient_id, timestamp) %>%
  group_by(patient_id) %>%
  fill(all_of(lab_cols), .direction = "down") %>%
  ungroup() %>%
  mutate(across(all_of(lab_cols), ~ replace_na(.x, median(.x, na.rm = TRUE))))

sum(is.na(vitals)); sum(is.na(labs))



# 04 - Save cleaned data
dir.create("data/processed", showWarnings = FALSE)
write_csv(patients, "data/processed/patients_clean.csv")
write_csv(vitals,   "data/processed/vital_signs_clean.csv")
write_csv(labs,     "data/processed/laboratory_results_clean.csv")
write_csv(history,  "data/processed/clinical_history_clean.csv")
write_csv(outcomes, "data/processed/sepsis_outcomes_clean.csv")
list.files("data/processed")
