# 03 - Train: split the data 70 / 15 / 15
library(tidyverse)
library(dplyr)
library(rsample)

features <- read_csv("data/processed/sepsis_features.csv", show_col_types = FALSE)

set.seed(42)
split1 <- initial_split(features, prop = 0.70, strata = sepsis_event)
train  <- training(split1)
rest   <- testing(split1)

split2 <- initial_split(rest, prop = 0.50, strata = sepsis_event)
valid  <- training(split2)
test   <- testing(split2)

nrow(train); nrow(valid); nrow(test)
mean(train$sepsis_event); mean(valid$sepsis_event); mean(test$sepsis_event)
length(intersect(train$patient_id, test$patient_id))



# Baseline: Logistic Regression
library(yardstick)

# make column names R-safe (e.g. "gender_Other/Not specified")
names(train) <- make.names(names(train)); names(valid) <- make.names(names(valid)); names(test) <- make.names(names(test))
x_cols <- setdiff(names(train), c("patient_id", "sepsis_event"))

# scale using training data only
means <- sapply(train[x_cols], mean)
sds   <- sapply(train[x_cols], sd); sds[sds == 0] <- 1
scale_x <- function(d) as.data.frame(scale(as.matrix(d[x_cols]), center = means, scale = sds))

tr_s <- scale_x(train); tr_s$sepsis_event <- train$sepsis_event
te_s <- scale_x(test)

# balanced class weights
w <- ifelse(train$sepsis_event == 1,
            nrow(train) / (2 * sum(train$sepsis_event == 1)),
            nrow(train) / (2 * sum(train$sepsis_event == 0)))

lr <- glm(sepsis_event ~ ., data = tr_s, family = binomial, weights = w)

# evaluate on the held-out test set
evaluate <- function(prob, truth) {
  res <- tibble(truth = factor(truth, levels = c(1, 0)),
                prob  = prob,
                pred  = factor(ifelse(prob >= 0.5, 1, 0), levels = c(1, 0)))
  tibble(roc_auc   = roc_auc(res, truth, prob)$.estimate,
         precision = precision(res, truth, pred)$.estimate,
         recall    = recall(res, truth, pred)$.estimate,
         f1        = f_meas(res, truth, pred)$.estimate)
}

lr_prob <- predict(lr, te_s, type = "response")
evaluate(lr_prob, test$sepsis_event)



# Main model: LightGBM (same settings as Python's HistGradientBoosting defaults)
library(lightgbm)

dtrain <- lgb.Dataset(as.matrix(train[x_cols]), label = train$sepsis_event, weight = w)

params <- list(objective = "binary",
               learning_rate = 0.1,
               num_leaves = 31,
               min_data_in_leaf = 20,
               max_bin = 255,
               seed = 42,
               verbose = -1)

lgbm <- lgb.train(params = params, data = dtrain, nrounds = 100)

lgb_prob <- predict(lgbm, as.matrix(test[x_cols]))
evaluate(lgb_prob, test$sepsis_event)



# High-risk cut-off check: 0.70 vs 0.80
n_sep <- sum(test$sepsis_event == 1)
for (cut in c(0.70, 0.80)) {
  high <- lgb_prob >= cut
  cat("Cut-off", cut,
      ": sepsis flagged High =", sum(high & test$sepsis_event == 1), "of", n_sep,
      "| false alarms =", sum(high & test$sepsis_event == 0), "\n")
}
cat("Sepsis patients scoring Low (below 0.35):", sum(lgb_prob < 0.35 & test$sepsis_event == 1), "\n")





# Save the model and settings
dir.create("models", showWarnings = FALSE)

lgb.save(lgbm, "models/sepsis_lgbm.txt")
saveRDS(list(feature_names = x_cols,
             medians       = sapply(train[x_cols], median),
             means = means, sds = sds,
             model_version = "sepsis_lgbm_r_v1"),
        "models/sepsis_model_settings.rds")

list.files("models")
