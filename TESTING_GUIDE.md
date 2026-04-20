# Testing Guide For Graders

This guide is written from the grader's point of view. The app is designed so that each required feature can be checked quickly.

## How to Run

From the project root:

```bash
Rscript -e "shiny::runApp('final', launch.browser = TRUE)"
```

Or from R:

```r
shiny::runApp("final")
```

## What To Check

The required grading areas are:

1. The app accepts a user-provided CSV file.
2. The app produces an overall Kaplan-Meier curve.
3. The app produces Kaplan-Meier curves stratified by major covariates.
4. The app performs a log-rank test.
5. The app fits a multivariable Cox proportional hazards model.

Extra-credit features included in this project:

- built-in demo dataset
- automatic data cleaning
- downloadable cleaned dataset
- downloadable Cox model results
- proportional hazards check

## Suggested Test Files

The following CSV files are included in the `final/` folder.

### 1. `sample_lung_survival.csv`

Best for:

- fast end-to-end testing
- realistic biomedical survival data
- checking overall KM, grouped KM, log-rank, and Cox model

Suggested settings:

- time variable: `survival_time`
- event variable: `status`
- event value: `event`
- covariates: `age`, `sex`, `ph.ecog`
- log-rank grouping variable: `sex`

Expected behavior:

- the app should generate all required outputs without errors
- stratified Kaplan-Meier curves by `sex` should appear
- a Cox table with hazard ratios should be shown

### 2. `test_clear_treatment_effect.csv`

Best for:

- checking whether the app can detect strong group differences
- testing a case where the log-rank test should look clearly significant

Suggested settings:

- time variable: `time`
- event variable: `status`
- event value: `event`
- covariates: `treatment`, `age`, `stage`
- log-rank grouping variable: `treatment`

Expected behavior:

- clear separation between treatment groups in Kaplan-Meier curves
- the log-rank test should show a strong treatment difference
- Cox model should show treatment as an important predictor

### 3. `test_heavy_censoring.csv`

Best for:

- checking whether censoring is handled correctly
- testing cases with fewer observed events

Suggested settings:

- time variable: `followup_days`
- event variable: `outcome`
- event value: `dead`
- covariates: `arm`, `age_group`, `marker`
- log-rank grouping variable: `arm`

Expected behavior:

- the app should still run despite a higher censoring proportion
- KM curves should still be produced
- Cox output should still appear if enough rows remain after cleaning

### 4. `test_missing_and_mixed_types.csv`

Best for:

- checking robustness to missing values
- checking nonstandard indicator labels
- checking automatic row cleaning

Suggested settings:

- time variable: `months_on_study`
- event variable: `event_flag`
- event value: `yes`
- covariates: `group`, `sex`, `biomarker`, `site`
- log-rank grouping variable: `group`

Expected behavior:

- rows with missing required values should be dropped automatically
- the app should still produce valid outputs using the remaining complete rows
- grouped Kaplan-Meier and Cox model tabs should still work

## Additional Corner-Case Test Files

These files are useful for checking whether the app behaves well on less standard inputs.

### 5. `test_numeric_event_codes.csv`

Best for:

- checking numeric event coding such as `0/1`
- confirming that the app can work when the event indicator is not written as text labels

Suggested settings:

- time variable: `os_days`
- event variable: `status_code`
- event value: `1`
- covariates: `treatment_group`, `age`, `stage`
- log-rank grouping variable: `treatment_group`

Expected behavior:

- the app should still run normally
- Kaplan-Meier, log-rank, and Cox outputs should all appear

### 6. `test_spaced_column_names.csv`

Best for:

- checking whether the app handles spaces in column names
- checking mixed-case column labels

Suggested settings:

- time variable: `Follow Up Days`
- event variable: `Event Status`
- event value: `Dead`
- covariates: `Treatment Arm`, `Biomarker Score`, `Sex At Birth`
- log-rank grouping variable: `Treatment Arm`

Expected behavior:

- the app should still run normally even though the column names contain spaces
- Kaplan-Meier, log-rank, and Cox outputs should all appear

### 7. `test_boolean_event_flags.csv`

Best for:

- checking logical / boolean event indicators
- testing inputs where the event column contains `TRUE/FALSE`

Suggested settings:

- time variable: `analysis_time`
- event variable: `event_happened`
- event value: `True`
  If the dropdown shows uppercase logical values, choose `TRUE`.
- covariates: `cohort`, `age_band`, `marker_level`
- log-rank grouping variable: `cohort`

Expected behavior:

- the app should still run normally
- Kaplan-Meier, log-rank, and Cox outputs should all appear

### 8. `test_invalid_times_cleaning.csv`

Best for:

- checking whether zero and negative time values are removed correctly
- confirming that the app can recover when some rows are invalid

Suggested settings:

- time variable: `time_to_event`
- event variable: `event_label`
- event value: `yes`
- covariates: `group`, `sex`, `biomarker`, `site`
- log-rank grouping variable: `group`

Expected behavior:

- rows with invalid time values should be dropped automatically
- enough valid rows should remain for the app to continue running
- Kaplan-Meier, log-rank, and Cox outputs should still appear

### 9. `test_too_few_usable_rows.csv`

Best for:

- checking whether the app gives a clear validation message when almost all rows are unusable after cleaning

Suggested settings:

- time variable: `months_followed`
- event variable: `status_text`
- event value: `event`
- covariates: `arm`, `site`, `age`

Expected behavior:

- the app should not crash
- instead, it should show the message that fewer than 5 usable rows remain after cleaning
- this file is mainly for validation-message testing, not for full analysis output

## Quick Grader Workflow

If a grader wants the shortest possible check, this sequence is enough:

1. Start the app.
2. Click `Use demo dataset`.
3. In `Data Setup`, confirm that data preview appears.
4. In `Kaplan-Meier`, confirm that the overall curve appears.
5. In `Log-Rank Test`, choose a grouping variable and confirm a test result table appears.
6. In `Cox Model`, confirm that hazard ratios and p-values appear.

If a grader wants to verify CSV upload specifically:

1. Upload `test_clear_treatment_effect.csv`.
2. Set `time`, `status`, and `event`.
3. Choose `treatment`, `age`, and `stage` as covariates.
4. Check grouped KM, log-rank, and Cox outputs.

If you want to test app robustness after the basic workflow:

1. Upload `test_spaced_column_names.csv` to check unusual column names.
2. Upload `test_numeric_event_codes.csv` to check `0/1` event coding.
3. Upload `test_invalid_times_cleaning.csv` to check automatic removal of invalid rows.
4. Upload `test_too_few_usable_rows.csv` to confirm that the app shows a friendly validation message instead of crashing.

## Notes

- Time values must be positive.
- Stratified Kaplan-Meier plots work best with categorical covariates.
- The app allows the user to choose which event-indicator value means an observed event, so it works with labels such as `event`, `dead`, or `yes`.
