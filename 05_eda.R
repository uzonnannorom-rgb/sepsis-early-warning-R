# 05 - EDA charts
library(tidyverse)
library(dplyr)
library(tidyr)
library(ggplot2)

vitals   <- read_csv("data/processed/vital_signs_clean.csv", show_col_types = FALSE)
outcomes <- read_csv("data/processed/sepsis_outcomes_clean.csv", show_col_types = FALSE)
dir.create("reports", showWarnings = FALSE)

# Chart 1: average heart rate and oxygen in the 24 hours before diagnosis (sepsis patients)
trend <- vitals %>%
  inner_join(outcomes, by = "patient_id") %>%
  filter(sepsis_event, timestamp <= diagnosis_time) %>%
  mutate(hours = floor(as.numeric(difftime(diagnosis_time, timestamp, units = "secs")) / 7200) * 2) %>%
  filter(hours < 24) %>%
  group_by(hours) %>%
  summarise(heart_rate = mean(heart_rate), oxygen_saturation = mean(oxygen_saturation)) %>%
  pivot_longer(-hours, names_to = "vital", values_to = "value")

p1 <- ggplot(trend, aes(x = hours, y = value, colour = vital)) +
  geom_line() +
  geom_point() +
  scale_x_reverse() +
  labs(title = "Vitals Trend Approaching Sepsis Diagnosis",
       x = "Hours before diagnosis", y = "Average value", colour = NULL) +
  theme_minimal()

print(p1)
ggsave("reports/vitals_trend.png", p1, width = 7, height = 5, dpi = 150)




# Chart 2: box plots of each vital sign, sepsis vs no sepsis
vital_cols <- c("heart_rate", "temperature", "oxygen_saturation", "respiratory_rate", "blood_pressure")

b <- vitals %>%
  inner_join(select(outcomes, patient_id, sepsis_event), by = "patient_id") %>%
  pivot_longer(all_of(vital_cols), names_to = "vital", values_to = "value")

p2 <- ggplot(b, aes(x = sepsis_event, y = value)) +
  geom_boxplot() +
  facet_wrap(~ vital, nrow = 1, scales = "free_y") +
  labs(title = "Vital Signs: Sepsis vs No Sepsis", x = "sepsis_event", y = NULL) +
  theme_minimal()

print(p2)
ggsave("reports/vitals_sepsis_vs_no_sepsis.png", p2, width = 14, height = 4, dpi = 150)




# Chart 3: sepsis patients before prediction time vs after diagnosis, and no-sepsis patients
stay <- vitals %>%
  group_by(patient_id) %>%
  summarise(first_time = min(timestamp), last_time = max(timestamp))

set.seed(7)
pred <- outcomes %>%
  select(patient_id, sepsis_event, diagnosis_time) %>%
  left_join(stay, by = "patient_id") %>%
  mutate(span_h   = pmax(as.numeric(difftime(last_time, first_time, units = "hours")), 1),
         offset_h = runif(n(), 0.4, 0.9) * span_h,
         prediction_time = if_else(sepsis_event, diagnosis_time - 9 * 3600, first_time + offset_h * 3600))

order <- c("No sepsis", "Sepsis: before prediction", "Sepsis: after diagnosis")

v <- vitals %>%
  inner_join(select(pred, patient_id, sepsis_event, diagnosis_time, prediction_time), by = "patient_id") %>%
  mutate(group = case_when(
    !sepsis_event ~ "No sepsis",
    timestamp <= prediction_time ~ "Sepsis: before prediction",
    timestamp > diagnosis_time ~ "Sepsis: after diagnosis",
    TRUE ~ NA_character_)) %>%
  filter(!is.na(group)) %>%
  mutate(group = factor(group, levels = order)) %>%
  pivot_longer(all_of(vital_cols), names_to = "vital", values_to = "value")

p3 <- ggplot(v, aes(x = group, y = value)) +
  geom_boxplot(outlier.shape = NA) +
  facet_wrap(~ vital, nrow = 1, scales = "free_y") +
  labs(title = "Vital signs: before prediction time vs after diagnosis", x = NULL, y = NULL) +
  theme_minimal() +
  theme(axis.text.x = element_text(angle = 20, hjust = 1))

print(p3)
ggsave("reports/vitals_before_vs_after.png", p3, width = 14, height = 4.5, dpi = 150)
