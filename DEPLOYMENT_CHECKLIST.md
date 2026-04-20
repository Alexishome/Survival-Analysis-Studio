# Deployment Checklist

Use this checklist before publishing the app to `shinyapps.io` or another hosting platform.

## 1. Core Files Present

- [ ] `app.R` exists in the `final/` folder
- [ ] `README.md` exists
- [ ] `TESTING_GUIDE.md` exists
- [ ] All intended test CSV files are present

Expected files:

- `sample_lung_survival.csv`
- `test_clear_treatment_effect.csv`
- `test_heavy_censoring.csv`
- `test_missing_and_mixed_types.csv`
- `test_numeric_event_codes.csv`
- `test_spaced_column_names.csv`
- `test_boolean_event_flags.csv`
- `test_invalid_times_cleaning.csv`
- `test_too_few_usable_rows.csv`

## 2. App Loads Correctly

- [ ] `Rscript -e "source('final/app.R', local = new.env())"` runs without error
- [ ] The app starts locally with `shiny::runApp("final")`
- [ ] The app opens in a browser

## 3. Required Assignment Features

- [ ] The app accepts a user-provided CSV file
- [ ] The app produces an overall Kaplan-Meier curve
- [ ] The app produces Kaplan-Meier curves stratified by major covariates
- [ ] The app performs a log-rank test
- [ ] The app fits a multivariable Cox proportional hazards model

## 4. Extra Features Clearly Visible

- [ ] Built-in demo dataset is available
- [ ] Automatic cleaning of invalid or incomplete rows is working
- [ ] Download cleaned analysis dataset button is visible
- [ ] Download Cox results button is visible
- [ ] Proportional hazards check is visible
- [ ] Home page clearly lists extra features

## 5. Biostatistical Interpretation Checks

- [ ] Data Setup shows rows removed during cleaning
- [ ] Data Setup / Notes show the selected event definition
- [ ] Kaplan-Meier page explains that KM is descriptive and unadjusted
- [ ] Log-rank page explains that log-rank is an unadjusted comparison
- [ ] Cox page explains that the Cox model is adjusted for the selected covariates
- [ ] Cox page avoids causal language

## 6. Recommended Functional Tests

### Basic success case

- [ ] `test_clear_treatment_effect.csv`
  - time = `time`
  - event variable = `status`
  - event value = `event`
  - covariates = `treatment`, `age`, `stage`
  - log-rank grouping variable = `treatment`

Expected:

- [ ] Overall KM appears
- [ ] Stratified KM appears
- [ ] Log-rank result appears
- [ ] Cox model result appears

### Robustness checks

- [ ] `test_spaced_column_names.csv` works
- [ ] `test_numeric_event_codes.csv` works
- [ ] `test_boolean_event_flags.csv` works
- [ ] `test_invalid_times_cleaning.csv` works after cleaning invalid rows
- [ ] `test_too_few_usable_rows.csv` shows a friendly validation message instead of crashing

## 7. Frontend Polish

- [ ] Top navigation tabs remain readable when selected
- [ ] Kaplan-Meier layout is not visually crowded
- [ ] Cox page layout is not visually crowded
- [ ] Value-box text does not wrap awkwardly
- [ ] No raw console-style output remains in the main report sections

## 8. Consistency Checks

- [ ] README descriptions match the actual app features
- [ ] TESTING_GUIDE instructions match the actual file names
- [ ] The app does not advertise features that were removed
- [ ] Recommended test file in README is still correct

## 9. Deployment Readiness

- [ ] `rsconnect` is installed locally
- [ ] `shinyapps.io` account information is configured
- [ ] The deployment command points to `/Users/alextang/Downloads/hw6/final`
- [ ] The published app opens successfully from a public URL
- [ ] The public URL works in a fresh browser session

## 10. Submission Readiness

- [ ] Online app link is available
- [ ] GitHub repository link is available
- [ ] Backup zip file is prepared
- [ ] Submission text includes the recommended test file
- [ ] Submission text mentions `TESTING_GUIDE.md`

## Self-Check Status From This Session

Already verified in this session:

- `app.R` loads successfully
- `README.md` and `TESTING_GUIDE.md` are present
- all planned CSV test files are present

Not yet verified in this session:

- final live deployment link
- manual click-through of every page after the most recent polish changes
- public access to the hosted app
