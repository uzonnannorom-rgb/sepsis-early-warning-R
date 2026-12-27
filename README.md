# ELVIRA: Early Sepsis Warning System (R version)

An R version of a machine learning model that estimates a patient's risk of sepsis **6–12 hours before clinical diagnosis**, built for Elvara Health's ELVIRA early warning and deterioration project.

The original was built in Python ([sepsis-early-warning](https://github.com/uzonnannorom-rgb/sepsis-early-warning)). This repository rebuilds the whole pipeline in R, from cleaning to prediction, and reaches very similar results.

## Results

Held-out test set of 751 patients:

| Model | ROC-AUC | Precision | Recall | F1 |
|---|---|---|---|---|
| **LightGBM (final)** | **0.953** | **0.990** | 0.872 | **0.928** |
| Logistic Regression (baseline) | 0.935 | 0.870 | 0.875 | 0.873 |

### Risk levels

| Level | Risk score | Action |
|---|---|---|
| Low | below 0.35 | Routine monitoring |
| Medium | 0.35 to 0.80 | Closer review |
| High | 0.80 and above | Alert to clinician |

At the High cut-off of 0.80, the model flags **86%** of sepsis patients as High (296 of 345), with only 2 false alarms.

## Approach

1. **Data:** five linked tables (patients, vital signs, laboratory results, clinical history, sepsis outcomes) covering 5,000 patients.
2. **Cleaning:** checks for duplicates and unknown patient IDs; missing readings filled with each patient's previous value, then the median.
3. **Prediction time:** 9 hours before diagnosis for sepsis patients, and a random point in the stay for others. Only data available at that moment is used.
4. **Features (44):** vital signs over the last 6 hours (mean, min, max, standard deviation, last value, rate of change per hour), laboratory results over the last 24 hours (mean, last value), age, number of conditions and gender.
5. **Split:** 70% training, 15% validation, 15% test, stratified, with no patient in more than one set.
6. **Models:** Logistic Regression (`glm`) as a baseline, and LightGBM with balanced class weights as the final model.

## Key finding from the analysis

Heart rate rises and oxygen saturation falls from about 10 hours before diagnosis, so warning signs are only just starting at the 9-hour prediction point.

![Vitals trend approaching sepsis diagnosis](reports/vitals_trend.png)

More charts are in [`reports/`](reports/).

## Example output

`04_predict.R` scores one patient and returns:

```
$ sepsis_risk_score: 1
$ risk_category    : "High"
$ prediction_window: "6-12 hours"
$ model_version    : "sepsis_lgbm_r_v1"
$ input_data_status: status "Complete"
$ key_risk_factors : "Older Age (68 years) - strongest factor in the model"
                     "Low Oxygen Saturation (93.0%)"
                     "Elevated Serum Lactate (3.10 mmol/L)"
                     "Elevated CRP Inflammatory Marker (85.0 mg/L)"
```

## Project structure

```
sepsis-early-warning-R/
├── sepsis-early-warning-R.Rproj
├── 01_load_data.R        # loads, checks and cleans the data
├── 02_features.R         # builds the 44 features
├── 03_train.R            # splits the data, trains and evaluates both models, saves the model
├── 04_predict.R          # scores one patient
├── 05_eda.R              # EDA charts
├── models/
│   ├── sepsis_lgbm.txt              # trained LightGBM model
│   └── sepsis_model_settings.rds    # feature names, training medians, model version
├── reports/              # EDA charts
└── README.md
```

## How to run

1. Install the packages (once):
   ```r
   install.packages(c("tidyverse", "lightgbm", "yardstick", "rsample"))
   ```
2. Open `sepsis-early-warning-R.Rproj` in RStudio.
3. Run the scripts in order, from `01_load_data.R` to `05_eda.R`.

## Data

The data is **not included** because it contains patient-level records. To run the pipeline, place these five files in `data/raw/`: `patients.csv`, `vital_signs.csv`, `laboratory_results.csv`, `clinical_history.csv`, `sepsis_outcomes.csv`.

## Limitations

- 46% of patients in the data have sepsis, far more than in a typical hospital, so real alert rates will differ.
- Age is the strongest factor in the model; a version without age should be tested.
- Some sepsis patients still score Low, so the model supports clinical judgement and does not replace it.
- The model must be validated on real hospital data before any clinical use.

## Tools

R, tidyverse (dplyr, tidyr, readr, ggplot2), LightGBM, rsample, yardstick

## Author

Uchechukwu U. Nnorom

