# Survival Analysis Studio

This project was developed for Final Project Option 1. It is an R Shiny app that lets a user upload a CSV file and automatically generate the core survival-analysis outputs required in the assignment:

- an overall Kaplan-Meier curve
- Kaplan-Meier curves stratified by major covariates
- a log-rank test
- a multivariable Cox proportional hazards model

The app is designed so that a grader can open it, test it quickly, and verify the required functionality without writing any code.

This app is intended for exploratory survival analysis of right-censored time-to-event data. The results depend on the selected time variable, event definition, and covariates, so users should verify those inputs before interpreting the outputs.

## Project Highlights

- User-provided CSV upload with no fixed column names required
- Automatic detection of likely time, event, and covariate columns
- Built-in demo dataset for immediate testing
- Automatic cleaning of invalid time values and incomplete rows
- Overall and stratified Kaplan-Meier analysis
- Log-rank testing with interpretation text
- Multivariable Cox regression with a cleaner web-style summary
- Proportional hazards assumption check using `cox.zph`
- Downloadable cleaned analysis dataset
- Downloadable Cox model results
- Grader-oriented testing guide and multiple test CSV files

## Recommended First Test

If you want the fastest end-to-end check, use:

- `test_clear_treatment_effect.csv`

Recommended settings:

- time variable: `time`
- event variable: `status`
- event value: `event`
- covariates: `treatment`, `age`, `stage`
- log-rank grouping variable: `treatment`

This file was designed to create clear group separation, so Kaplan-Meier, log-rank, and Cox model outputs are easy to verify.

## Files Included

- `app.R`: main Shiny application
- `TESTING_GUIDE.md`: step-by-step grader instructions
- `sample_lung_survival.csv`: realistic built-in survival example
- `test_clear_treatment_effect.csv`: strong treatment effect for fast grading
- `test_heavy_censoring.csv`: higher censoring-rate test case
- `test_missing_and_mixed_types.csv`: missing values and mixed-type inputs
- `test_numeric_event_codes.csv`: numeric `0/1` event coding
- `test_spaced_column_names.csv`: column names with spaces and mixed case
- `test_boolean_event_flags.csv`: boolean event indicators
- `test_invalid_times_cleaning.csv`: invalid times for cleaning checks
- `test_too_few_usable_rows.csv`: validation-message stress test

## How To Run Locally

From the project root:

```bash
Rscript -e "shiny::runApp('final', launch.browser = TRUE)"
```

Or from R:

```r
shiny::runApp("final")
```

## How A Grader Can Evaluate The App Quickly

1. Start the app.
2. Click `Use demo dataset` or upload `test_clear_treatment_effect.csv`.
3. In `Data Setup`, confirm that the uploaded data preview appears.
4. In `Kaplan-Meier`, confirm that both overall and stratified outputs appear.
5. In `Log-Rank Test`, confirm that a result table and interpretation appear.
6. In `Cox Model`, confirm that hazard ratios, confidence intervals, p-values, and proportional hazards checks appear.

More detailed testing steps are included in `TESTING_GUIDE.md`.

## Expected Input Structure

The uploaded CSV should contain:

- one positive time-to-event or follow-up column
- one event indicator column
- at least one useful covariate for grouping or modeling

The app allows the user to choose:

- the time variable
- the event indicator variable
- which value represents an observed event
- which covariates to use in the Cox model and stratified Kaplan-Meier plots

So the uploaded file does not need fixed variable names.

## Statistical Notes

- Kaplan-Meier curves in this app are descriptive and unadjusted.
- The log-rank test is an unadjusted comparison of survival curves across groups.
- The Cox proportional hazards model provides adjusted hazard-ratio estimates based on the selected covariates.
- Rows with nonpositive time values or missing required analysis fields are removed before analysis.
- Users should verify the selected event variable and event value before interpreting results.
- Hazard ratios above 1 indicate higher relative hazard, while hazard ratios below 1 indicate lower relative hazard compared with the reference level.
- Hazard ratios should not be interpreted as causal effects without an appropriate study design.
- This app is intended for teaching, demonstration, and exploratory analysis rather than full protocol-driven reporting.

## Notes

- Time values must be positive after cleaning.
- Stratified Kaplan-Meier plots work best with categorical covariates.
- Some test files are intended to verify robustness and validation messages, not only successful analyses.
- The built-in example is based on the `survival::lung` dataset.
