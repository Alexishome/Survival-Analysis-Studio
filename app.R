library(shiny)
library(bslib)
library(DT)
library(survival)

app_theme <- bs_theme(
  version = 5,
  bootswatch = "flatly",
  primary = "#176087",
  secondary = "#e4eff5",
  base_font = font_google("Source Sans 3"),
  heading_font = font_google("Merriweather Sans"),
  code_font = font_google("JetBrains Mono")
)

format_p <- function(x) {
  if (is.na(x)) {
    return(NA_character_)
  }
  if (x < 0.001) {
    return("<0.001")
  }
  sprintf("%.3f", x)
}

safe_name <- function(x) {
  gsub("[^A-Za-z0-9_]+", "_", x)
}

`%||%` <- function(x, y) {
  if (is.null(x) || length(x) == 0) y else x
}

pick_valid_single <- function(current, choices, fallback) {
  if (!is.null(current) && length(current) == 1 && current %in% choices) {
    return(current)
  }
  fallback
}

pick_valid_multi <- function(current, choices, fallback) {
  current <- current %||% character(0)
  keep <- intersect(current, choices)
  if (length(keep)) {
    return(keep)
  }
  intersect(fallback, choices)
}

guess_time_var <- function(df) {
  cols <- names(df)
  lower_cols <- tolower(cols)
  priority_patterns <- c("time", "survival", "followup", "follow_up", "days", "months")

  for (pat in priority_patterns) {
    hit <- cols[grepl(pat, lower_cols, fixed = TRUE)]
    if (length(hit)) {
      return(hit[1])
    }
  }

  numeric_cols <- cols[vapply(df, is.numeric, logical(1))]
  if (length(numeric_cols)) {
    return(numeric_cols[1])
  }

  cols[1]
}

guess_event_var <- function(df, time_var) {
  cols <- setdiff(names(df), time_var)
  lower_cols <- tolower(cols)
  priority_patterns <- c("status", "event", "outcome", "death", "dead", "censor", "flag")

  for (pat in priority_patterns) {
    hit <- cols[grepl(pat, lower_cols, fixed = TRUE)]
    if (length(hit)) {
      return(hit[1])
    }
  }

  low_cardinality <- cols[vapply(df[cols], function(x) length(unique(na.omit(x))) <= 5, logical(1))]
  if (length(low_cardinality)) {
    return(low_cardinality[1])
  }

  cols[1]
}

guess_event_value <- function(df, event_var) {
  vals <- unique(as.character(df[[event_var]]))
  lower_vals <- tolower(vals)
  preferred <- c("event", "dead", "death", "yes", "1", "true", "deceased")

  for (pref in preferred) {
    idx <- which(lower_vals == pref)
    if (length(idx)) {
      return(vals[idx[1]])
    }
  }

  vals[1]
}

guess_covariates <- function(df, time_var, event_var, max_covariates = 4) {
  candidates <- setdiff(names(df), c(time_var, event_var))
  if (!length(candidates)) {
    return(character(0))
  }

  id_like <- grepl("(?:^id$|^id_|_id$|^record|^patient|^subject|^studyid|^inst$|^sample|code$)", tolower(candidates), perl = TRUE)
  candidates <- candidates[!id_like]
  if (!length(candidates)) {
    return(character(0))
  }

  # Exclude near-identifier columns with extremely high uniqueness.
  high_uniqueness <- vapply(candidates, function(nm) {
    x <- df[[nm]]
    prop_unique <- length(unique(stats::na.omit(x))) / max(1, sum(!is.na(x)))
    prop_unique > 0.9
  }, logical(1))
  candidates <- candidates[!high_uniqueness]
  if (!length(candidates)) {
    return(character(0))
  }

  score <- vapply(candidates, function(nm) {
    x <- df[[nm]]
    if (is.character(x) || is.factor(x) || is.logical(x)) {
      return(3)
    }
    if (is.numeric(x)) {
      return(2)
    }
    1
  }, numeric(1))

  head(candidates[order(score, decreasing = TRUE)], max_covariates)
}

prep_survival_data <- function(df, time_var, event_var, event_value, covariates) {
  keep_vars <- unique(c(time_var, event_var, covariates))
  dat <- df[, keep_vars, drop = FALSE]

  dat[[time_var]] <- suppressWarnings(as.numeric(dat[[time_var]]))
  dat[[event_var]] <- as.character(dat[[event_var]])
  dat$.event <- ifelse(dat[[event_var]] == event_value, 1, 0)

  dat <- dat[is.finite(dat[[time_var]]) & dat[[time_var]] > 0, , drop = FALSE]
  dat <- dat[!is.na(dat$.event), , drop = FALSE]
  dat <- dat[complete.cases(dat[, c(time_var, ".event", covariates), drop = FALSE]), , drop = FALSE]

  for (nm in covariates) {
    col <- dat[[nm]]
    if (is.character(col)) {
      dat[[nm]] <- factor(col)
    }
    if (is.logical(col)) {
      dat[[nm]] <- factor(col, levels = c(FALSE, TRUE))
    }
  }

  dat
}

major_covariates <- function(df, selected_covariates, max_covariates = 3) {
  if (!length(selected_covariates)) {
    return(character(0))
  }

  candidates <- selected_covariates[
    vapply(selected_covariates, function(nm) {
      col <- df[[nm]]
      is.factor(col) || is.character(col) || is.logical(col)
    }, logical(1))
  ]

  head(candidates, max_covariates)
}

lung_demo_data <- local({
  dat <- survival::lung
  dat$status <- ifelse(dat$status == 2, "event", "censored")
  dat$sex <- factor(dat$sex, levels = c(1, 2), labels = c("Male", "Female"))
  dat$ph.ecog <- factor(dat$ph.ecog)
  dat$ph.karno <- as.numeric(dat$ph.karno)
  dat$pat.karno <- as.numeric(dat$pat.karno)
  dat$meal.cal <- as.numeric(dat$meal.cal)
  dat$wt.loss <- as.numeric(dat$wt.loss)
  names(dat)[names(dat) == "time"] <- "survival_time"
  dat
})

ui <- page_navbar(
  title = "Survival Analysis Studio",
  theme = app_theme,
  navbar_options = navbar_options(bg = "#176087", theme = "dark"),
  header = div(
    tags$style(HTML("
      .navbar .nav-link {
        color: rgba(255, 255, 255, 0.92) !important;
        font-weight: 600;
      }
      .navbar .nav-link:hover,
      .navbar .nav-link:focus {
        color: #ffffff !important;
        background-color: rgba(255, 255, 255, 0.12) !important;
        border-radius: 0.6rem;
      }
      .navbar .nav-link.active,
      .navbar .nav-item.show .nav-link {
        color: #0e3a52 !important;
        background-color: #dceef8 !important;
        border-radius: 0.6rem;
      }
      .navbar .navbar-brand {
        color: #ffffff !important;
        font-weight: 700;
      }
      .compact-metrics .value-box-title {
        font-size: 0.82rem !important;
        line-height: 1.1 !important;
        white-space: normal !important;
      }
      .compact-metrics .value-box-value {
        font-size: 1.15rem !important;
        line-height: 1.1 !important;
      }
      .value-box .value-box-value {
        font-size: 1.15rem;
        line-height: 1.2;
        white-space: normal !important;
        word-break: break-word;
      }
      .value-box .value-box-title {
        white-space: normal !important;
        line-height: 1.15;
      }
    ")),
    div(
      class = "px-4 pt-3 pb-2",
      style = "background: linear-gradient(135deg, #f7fbfd 0%, #ebf4f8 100%); border-bottom: 1px solid #d5e4ec;",
      h2("Upload a CSV and generate survival analysis results"),
      p(
        class = "mb-0",
        "This app creates an overall Kaplan-Meier curve, stratified Kaplan-Meier curves, a log-rank test, and a multivariable Cox proportional hazards model."
      )
    )
  ),
  nav_panel(
    "Home",
    layout_column_wrap(
      width = 1/2,
      card(
        full_screen = TRUE,
        card_header("What This App Does"),
        tags$div(
          class = "p-3",
          tags$p("This project was built for users to upload a CSV file and run a complete basic survival-analysis workflow."),
          tags$ul(
            tags$li("Overall Kaplan-Meier curve"),
            tags$li("Kaplan-Meier curves stratified by major covariates"),
            tags$li("Log-rank test"),
            tags$li("Multivariable Cox proportional hazards model")
          )
        )
      ),
      card(
        full_screen = TRUE,
        card_header("Extra Features"),
        tags$div(
          class = "p-3",
          tags$ul(
            tags$li("Built-in demo dataset for quick testing"),
            tags$li("Automatic data cleaning for nonpositive time values and missing rows"),
            tags$li("Downloadable cleaned analysis dataset"),
            tags$li("Downloadable Cox model results"),
            tags$li("Proportional hazards assumption check using cox.zph")
          )
        )
      ),
      card(
        full_screen = TRUE,
        card_header("How to Use It"),
        tags$div(
          class = "p-3",
          tags$ol(
            tags$li("Open the Data Setup tab and either click ", tags$code("Use demo dataset"), " or upload one of the provided CSV test files."),
            tags$li("Choose the time variable, event indicator variable, event value, and covariates."),
            tags$li("Open the Kaplan-Meier tab and confirm that both the overall curve and stratified curves appear."),
            tags$li("Open the Log-Rank Test tab and confirm that a test result table and interpretation are shown."),
            tags$li("Open the Cox Model tab and confirm that hazard ratios, confidence intervals, p-values, and the PH check are produced.")
          ),
          tags$p("Suggested test files are described in ", tags$code("TESTING_GUIDE.md"), ".")
        )
      ),
      card(
        full_screen = TRUE,
        card_header("Recommended Inputs"),
        tags$div(
          class = "p-3",
          tags$p("The app does not require fixed column names. It works best when the uploaded CSV contains:"),
          tags$ul(
            tags$li("one positive survival-time column"),
            tags$li("one event indicator column"),
            tags$li("at least one categorical grouping variable for stratified KM and log-rank testing"),
            tags$li("one or more covariates for Cox modeling")
          )
        )
      )
    )
  ),
  nav_panel(
    "Data Setup",
    layout_sidebar(
      sidebar = sidebar(
        width = 360,
        fileInput("file", "Upload CSV", accept = ".csv"),
        actionButton("use_demo", "Use demo dataset", class = "btn-primary"),
        tags$hr(),
        uiOutput("column_controls"),
        tags$hr(),
        downloadButton("download_clean_data", "Download analysis dataset")
      ),
      layout_column_wrap(
        width = 1/4,
        value_box(title = "Rows Used", value = textOutput("n_rows", inline = TRUE)),
        value_box(title = "Events", value = textOutput("n_events", inline = TRUE)),
        value_box(title = "Censoring Rate", value = textOutput("censor_rate", inline = TRUE)),
        value_box(title = "Rows Removed", value = textOutput("n_removed", inline = TRUE))
      ),
      uiOutput("data_setup_status"),
      card(
        full_screen = TRUE,
        card_header("Data Preview"),
        DTOutput("data_preview")
      ),
      card(
        full_screen = TRUE,
        card_header("Variable Summary"),
        DTOutput("variable_summary")
      )
    )
  ),
  nav_panel(
    "Kaplan-Meier",
    layout_columns(
      col_widths = c(6, 6),
      div(
        card(
          full_screen = TRUE,
          card_header("Overall Kaplan-Meier Curve"),
          plotOutput("km_overall", height = 420)
        ),
        br(),
        card(
          full_screen = TRUE,
          card_header("Stratified Kaplan-Meier Curves"),
          uiOutput("km_stratified_ui")
        )
      ),
      div(
        card(
          full_screen = TRUE,
          card_header("Overall Survival Table"),
          DTOutput("km_overall_table")
        ),
        br(),
        card(
          full_screen = TRUE,
          card_header("Kaplan-Meier Interpretation"),
          htmlOutput("km_overall_note")
        ),
        br(),
      card(
        full_screen = TRUE,
        card_header("Notes"),
        htmlOutput("analysis_notes")
      )
      )
    )
  ),
  nav_panel(
    "Log-Rank Test",
    layout_sidebar(
      sidebar = sidebar(
        width = 320,
        uiOutput("logrank_group_ui")
      ),
      card(
        full_screen = TRUE,
        card_header("Log-Rank Test Result"),
        DTOutput("logrank_table")
      ),
      card(
        full_screen = TRUE,
        card_header("Interpretation"),
        htmlOutput("logrank_text")
      ),
      card(
        full_screen = TRUE,
        card_header("Method Note"),
        htmlOutput("logrank_note")
      )
    )
  ),
  nav_panel(
    "Cox Model",
    layout_sidebar(
      sidebar = sidebar(
        width = 340,
        helpText("Choose covariates for the multivariable Cox proportional hazards model."),
        uiOutput("cox_covariates_ui"),
        checkboxInput("show_ph", "Run proportional hazards test", TRUE),
        downloadButton("download_cox", "Download Cox Results")
      ),
      layout_columns(
        col_widths = c(7, 5),
        div(
          card(
            full_screen = TRUE,
            card_header("Cox Regression Results"),
            DTOutput("cox_table")
          ),
          br(),
          card(
            full_screen = TRUE,
            card_header("Proportional Hazards Check"),
            conditionalPanel(
              "input.show_ph",
              div(
                class = "compact-metrics",
                layout_column_wrap(
                  width = 1/2,
                  value_box(title = "Global PH Test", value = textOutput("ph_global_p", inline = TRUE)),
                  value_box(title = "Assessment", value = textOutput("ph_global_note", inline = TRUE))
                )
              ),
              DTOutput("ph_table"),
              htmlOutput("ph_summary")
            )
          )
        ),
        div(
      card(
        full_screen = TRUE,
        card_header("Model Summary"),
            div(
              class = "compact-metrics",
              layout_column_wrap(
                width = 1/3,
                value_box(title = "Subjects Used", value = textOutput("cox_n", inline = TRUE)),
                value_box(title = "Observed Events", value = textOutput("cox_events", inline = TRUE)),
                value_box(title = "Concordance", value = textOutput("cox_concordance", inline = TRUE))
              )
            ),
            htmlOutput("cox_summary"),
            htmlOutput("cox_note")
          )
        )
      )
    )
  )
)

server <- function(input, output, session) {
  source_data <- reactiveVal(lung_demo_data)

  observeEvent(input$use_demo, {
    source_data(lung_demo_data)
    showNotification("Loaded the built-in lung dataset example.", type = "message")
  })

  observeEvent(input$file, {
    req(input$file)
    dat <- tryCatch(
      read.csv(input$file$datapath, stringsAsFactors = FALSE, check.names = FALSE),
      error = function(e) NULL
    )
    validate(need(!is.null(dat), "Unable to read the uploaded CSV file."))
    source_data(dat)
    showNotification("CSV uploaded successfully.", type = "message")
  })

  output$column_controls <- renderUI({
    df <- source_data()
    req(df)

    cols <- names(df)
    guessed_time <- guess_time_var(df)
    default_time <- pick_valid_single(input$time_var, cols, guessed_time)

    guessed_event <- guess_event_var(df, default_time)
    event_choices <- setdiff(cols, default_time)
    default_event <- pick_valid_single(input$event_var, event_choices, guessed_event)

    candidate_covars <- setdiff(cols, c(default_time, default_event))
    guessed_covariates <- guess_covariates(df, default_time, default_event)
    default_covariates <- pick_valid_multi(input$covariates, candidate_covars, guessed_covariates)

    tagList(
      selectInput("time_var", "Time variable", choices = cols, selected = default_time),
      selectInput("event_var", "Event indicator variable", choices = event_choices, selected = default_event),
      uiOutput("event_value_ui"),
      selectizeInput(
        "covariates",
        "Covariates for Cox model and stratified KM",
        choices = candidate_covars,
        selected = default_covariates,
        multiple = TRUE,
        options = list(placeholder = "Choose one or more covariates")
      )
    )
  })

  output$event_value_ui <- renderUI({
    df <- source_data()
    req(df, input$event_var, input$event_var %in% names(df))
    vals <- unique(as.character(df[[input$event_var]]))
    guessed_val <- guess_event_value(df, input$event_var)
    default_val <- pick_valid_single(input$event_value, vals, guessed_val)
    selectInput("event_value", "Value representing an observed event", choices = vals, selected = default_val)
  })

  analysis_data <- reactive({
    df <- source_data()
    req(df, input$time_var, input$event_var, input$event_value)
    validate(need(input$time_var %in% names(df), "Waiting for the uploaded file columns to finish loading."))
    validate(need(input$event_var %in% names(df), "Waiting for the uploaded event column selection to update."))

    covars <- intersect(input$covariates %||% character(0), names(df))
    dat <- prep_survival_data(df, input$time_var, input$event_var, input$event_value, covars)
    validate(need(
      nrow(dat) >= 5,
      paste(
        "Fewer than 5 usable rows remain after cleaning.",
        "Please check that the selected time variable, event indicator variable, and event value are correct."
      )
    ))

    clean_names <- names(dat)
    names(dat) <- vapply(clean_names, safe_name, character(1))
    attr(dat, "original_names") <- setNames(names(dat), clean_names)
    attr(dat, "time_var_clean") <- safe_name(input$time_var)
    attr(dat, "event_var_clean") <- safe_name(".event")
    attr(dat, "covariates_clean") <- vapply(covars, safe_name, character(1))
    dat
  })

  cleaning_stats <- reactive({
    df <- source_data()
    req(df, input$time_var, input$event_var, input$event_value)
    covars <- intersect(input$covariates %||% character(0), names(df))

    dat <- prep_survival_data(df, input$time_var, input$event_var, input$event_value, covars)
    raw_n <- nrow(df)
    kept_n <- nrow(dat)
    removed_n <- raw_n - kept_n
    events_n <- if (kept_n > 0) sum(dat$.event, na.rm = TRUE) else 0
    censor_rate <- if (kept_n > 0) mean(dat$.event == 0, na.rm = TRUE) else 0

    list(
      raw_n = raw_n,
      removed_n = removed_n,
      kept_n = kept_n,
      events_n = events_n,
      censor_rate = censor_rate,
      event_value = input$event_value
    )
  })

  output$n_rows <- renderText({
    cleaning_stats()$kept_n
  })

  output$n_events <- renderText({
    cleaning_stats()$events_n
  })

  output$censor_rate <- renderText({
    censor_rate <- cleaning_stats()$censor_rate
    if (is.na(censor_rate) || !is.finite(censor_rate)) {
      censor_rate <- 0
    }
    sprintf("%.1f%%", 100 * censor_rate)
  })

  output$n_removed <- renderText({
    cleaning_stats()$removed_n
  })

  output$data_setup_status <- renderUI({
    state <- tryCatch(
      {
        analysis_data()
        list(ok = TRUE, message = NULL)
      },
      error = function(e) {
        msg <- conditionMessage(e)
        if (!nzchar(msg)) {
          msg <- "Please check that the selected time variable, event indicator variable, and event value are correct."
        }
        list(ok = FALSE, message = msg)
      }
    )

    if (isTRUE(state$ok)) {
      return(NULL)
    }

    div(
      class = "alert alert-warning mt-2",
      role = "alert",
      strong("Data validation note: "),
      state$message
    )
  })

  output$data_preview <- renderDT({
    datatable(analysis_data(), options = list(pageLength = 8, scrollX = TRUE))
  })

  output$variable_summary <- renderDT({
    dat <- analysis_data()
    summary_df <- data.frame(
      variable = names(dat),
      class = vapply(dat, function(x) class(x)[1], character(1)),
      missing = vapply(dat, function(x) sum(is.na(x)), numeric(1)),
      unique_values = vapply(dat, function(x) length(unique(x)), numeric(1))
    )
    datatable(summary_df, options = list(dom = "t", scrollX = TRUE))
  })

  km_fit <- reactive({
    dat <- analysis_data()
    time_var <- attr(dat, "time_var_clean")
    event_var <- attr(dat, "event_var_clean")
    f <- as.formula(paste0("Surv(`", time_var, "`, `", event_var, "`) ~ 1"))
    survfit(f, data = dat)
  })

  output$km_overall <- renderPlot({
    fit <- km_fit()
    plot(
      fit,
      conf.int = TRUE,
      col = "#176087",
      lwd = 3,
      xlab = "Time",
      ylab = "Survival Probability",
      main = "Overall Kaplan-Meier Curve",
      mark.time = TRUE
    )
  }, width = 900, height = 420)

  output$km_overall_table <- renderDT({
    s <- summary(km_fit())
    out <- data.frame(
      Time = round(s$time, 3),
      `At Risk` = s$n.risk,
      Events = s$n.event,
      Censored = s$n.censor,
      Survival = round(s$surv, 4),
      `Std. Error` = round(s$std.err, 4),
      `95% CI Lower` = round(s$lower, 4),
      `95% CI Upper` = round(s$upper, 4),
      check.names = FALSE
    )
    datatable(out, options = list(pageLength = 10, scrollX = TRUE))
  })

  output$km_overall_note <- renderUI({
    fit <- km_fit()
    s <- summary(fit)
    surv_table <- summary(fit)$table
    median_surv <- unname(surv_table["median"])
    events <- sum(s$n.event)
    clean <- cleaning_stats()
    HTML(paste0(
      "<div class='p-3'>",
      "<p>This overall Kaplan-Meier curve summarizes the estimated survival experience for all subjects included in the current analysis dataset.</p>",
      "<p><strong>Observed events:</strong> ", events, "</p>",
      "<p><strong>Rows removed during cleaning:</strong> ", clean$removed_n, "</p>",
      "<p><strong>Estimated median survival:</strong> ",
      if (is.na(median_surv) || !is.finite(median_surv)) "Not reached" else round(median_surv, 2),
      "</p>",
      "<p>The confidence band reflects uncertainty in the estimated survival curve over time.</p>",
      "<p><strong>Method note:</strong> Kaplan-Meier curves are descriptive and unadjusted. They summarize observed survival patterns but do not adjust for other covariates.</p>",
      "</div>"
    ))
  })

  output$km_stratified_ui <- renderUI({
    dat <- analysis_data()
    covars <- major_covariates(dat, attr(dat, "covariates_clean"))
    if (!length(covars)) {
      return(tags$p("Choose at least one categorical covariate to generate stratified Kaplan-Meier curves."))
    }

    plots <- lapply(seq_along(covars), function(i) {
      plotOutput(outputId = paste0("km_strat_", i), height = 480)
    })
    do.call(tagList, plots)
  })

  observe({
    dat <- analysis_data()
    covars <- major_covariates(dat, attr(dat, "covariates_clean"))
    time_var <- attr(dat, "time_var_clean")
    event_var <- attr(dat, "event_var_clean")

    for (i in seq_along(covars)) {
      local({
        idx <- i
        covar <- covars[idx]
        output[[paste0("km_strat_", idx)]] <- renderPlot({
          f <- as.formula(paste0("Surv(`", time_var, "`, `", event_var, "`) ~ `", covar, "`"))
          fit <- survfit(f, data = dat)
          n_strata <- max(1, length(fit$strata))
          cols <- grDevices::hcl.colors(n_strata, "Dark 3")
          old_par <- par(no.readonly = TRUE)
          on.exit(par(old_par), add = TRUE)
          par(mar = c(4.5, 4.5, 3, 1.5), xpd = NA)
          plot(
            fit,
            conf.int = FALSE,
            col = cols,
            lwd = 3,
            xlab = "Time",
            ylab = "Survival Probability",
            main = paste("Stratified Kaplan-Meier Curve by", covar),
            mark.time = TRUE
          )
          if (!is.null(fit$strata)) {
            legend(
              "topright",
              legend = names(fit$strata),
              col = cols,
              lwd = 3,
              bty = "n",
              title = covar,
              cex = 0.9,
              inset = c(0.01, 0.01)
            )
          }
        }, width = 900, height = 480)
        outputOptions(output, paste0("km_strat_", idx), suspendWhenHidden = FALSE)
      })
    }
  })

  output$analysis_notes <- renderUI({
    dat <- analysis_data()
    covars <- major_covariates(dat, attr(dat, "covariates_clean"))
    clean <- cleaning_stats()
    HTML(
      paste0(
        "<p><strong>Rows analyzed:</strong> ", nrow(dat), " of ", clean$raw_n, "</p>",
        "<p><strong>Rows removed during cleaning:</strong> ", clean$removed_n, "</p>",
        "<p><strong>Observed events:</strong> ", sum(dat$.event), "</p>",
        "<p><strong>Selected event definition:</strong> observations with value <code>", clean$event_value, "</code> are treated as observed events.</p>",
        "<p><strong>Selected time variable:</strong> ", attr(dat, "time_var_clean"), "</p>",
        "<p><strong>Major stratified covariates shown:</strong> ",
        if (length(covars)) paste(covars, collapse = ", ") else "None selected", "</p>",
        "<p>Tip: categorical covariates work best for stratified Kaplan-Meier plots.</p>",
        "<p><strong>Biostatistical note:</strong> stratified Kaplan-Meier curves are unadjusted comparisons and should be interpreted separately from the adjusted Cox model.</p>"
      )
    )
  })

  output$logrank_group_ui <- renderUI({
    dat <- analysis_data()
    choices <- attr(dat, "covariates_clean")
    if (!length(choices)) {
      return(helpText("Choose at least one covariate in Data Setup to run a log-rank test."))
    }
    selectInput(
      "logrank_group",
      "Grouping variable",
      choices = choices,
      selected = pick_valid_single(input$logrank_group, choices, choices[1])
    )
  })

  logrank_result <- reactive({
    req(input$logrank_group)
    dat <- analysis_data()
    time_var <- attr(dat, "time_var_clean")
    event_var <- attr(dat, "event_var_clean")
    group_var <- input$logrank_group
    validate(need(length(unique(dat[[group_var]])) >= 2, "The grouping variable must have at least two groups."))

    f <- as.formula(paste0("Surv(`", time_var, "`, `", event_var, "`) ~ `", group_var, "`"))
    fit <- survdiff(f, data = dat)
    p_val <- 1 - pchisq(fit$chisq, df = max(length(fit$n) - 1, 1))

    data.frame(
      grouping_variable = group_var,
      n_groups = length(fit$n),
      chisq = round(fit$chisq, 4),
      df = max(length(fit$n) - 1, 1),
      p_value = signif(p_val, 4)
    )
  })

  output$logrank_table <- renderDT({
    datatable(logrank_result(), options = list(dom = "t"))
  })

  output$logrank_text <- renderUI({
    res <- logrank_result()
    p_val <- res$p_value[[1]]
    msg <- if (is.na(p_val)) {
      "The log-rank p-value could not be computed."
    } else if (p_val < 0.05) {
      paste("There is evidence that survival differs across groups for", res$grouping_variable[[1]], "(p =", format_p(p_val), ").")
    } else {
      paste("No statistically significant survival difference was detected across groups for", res$grouping_variable[[1]], "(p =", format_p(p_val), ").")
    }
    HTML(paste0("<p>", msg, "</p>"))
  })

  output$logrank_note <- renderUI({
    HTML(
      paste0(
        "<div class='p-3'>",
        "<p><strong>Biostatistical note:</strong> the log-rank test is an unadjusted comparison of survival curves across the selected groups.</p>",
        "<p>It does not control for additional covariates, so its interpretation should be distinguished from the adjusted Cox proportional hazards model.</p>",
        "</div>"
      )
    )
  })

  output$cox_covariates_ui <- renderUI({
    choices <- attr(analysis_data(), "covariates_clean")
    if (!length(choices)) {
      return(helpText("Choose covariates in Data Setup to fit the Cox model."))
    }
    selectizeInput(
      "cox_covariates",
      "Covariates in the Cox model",
      choices = choices,
      selected = pick_valid_multi(input$cox_covariates, choices, choices),
      multiple = TRUE
    )
  })

  cox_fit <- reactive({
    req(input$cox_covariates)
    dat <- analysis_data()
    time_var <- attr(dat, "time_var_clean")
    event_var <- attr(dat, "event_var_clean")
    validate(need(length(input$cox_covariates) >= 1, "Choose at least one covariate for the Cox model."))
    rhs <- paste(paste0("`", input$cox_covariates, "`"), collapse = " + ")
    f <- as.formula(paste0("Surv(`", time_var, "`, `", event_var, "`) ~ ", rhs))
    coxph(f, data = dat, x = TRUE)
  })

  cox_results_table <- reactive({
    fit <- cox_fit()
    s <- summary(fit)
    data.frame(
      term = rownames(s$coefficients),
      hazard_ratio = s$conf.int[, "exp(coef)"],
      lower_95 = s$conf.int[, "lower .95"],
      upper_95 = s$conf.int[, "upper .95"],
      p_value = s$coefficients[, "Pr(>|z|)"],
      row.names = NULL,
      check.names = FALSE
    )
  })

  output$cox_n <- renderText({
    fit <- cox_fit()
    fit$n
  })

  output$cox_events <- renderText({
    fit <- cox_fit()
    fit$nevent
  })

  output$cox_concordance <- renderText({
    s <- summary(cox_fit())
    sprintf("%.3f", s$concordance[1])
  })

  output$cox_table <- renderDT({
    out <- cox_results_table()
    out$hazard_ratio <- round(out$hazard_ratio, 3)
    out$lower_95 <- round(out$lower_95, 3)
    out$upper_95 <- round(out$upper_95, 3)
    out$p_value <- vapply(out$p_value, format_p, character(1))
    datatable(out, options = list(pageLength = 10, scrollX = TRUE))
  })

  output$cox_summary <- renderUI({
    fit <- cox_fit()
    s <- summary(fit)
    coefs <- cox_results_table()
    best_idx <- if (nrow(coefs)) which.min(coefs$p_value) else integer(0)

    likelihood_p <- pchisq(s$logtest["test"], df = s$logtest["df"], lower.tail = FALSE)
    wald_p <- pchisq(s$waldtest["test"], df = s$waldtest["df"], lower.tail = FALSE)
    score_p <- pchisq(s$sctest["test"], df = s$sctest["df"], lower.tail = FALSE)

    top_effect <- if (length(best_idx) == 1) {
      paste0(
        "<p><strong>Most statistically important term:</strong> ",
        coefs$term[best_idx],
        " with hazard ratio ",
        sprintf('%.3f', coefs$hazard_ratio[best_idx]),
        " and p-value ",
        format_p(coefs$p_value[best_idx]),
        ".</p>"
      )
    } else {
      "<p>No coefficient summary is available.</p>"
    }

    HTML(paste0(
      "<div class='p-3'>",
      "<p>This multivariable Cox proportional hazards model estimates how the selected covariates are associated with the hazard of the event over time.</p>",
      "<p><strong>Covariates in model:</strong> ", paste(input$cox_covariates, collapse = ", "), "</p>",
      "<p><strong>Likelihood ratio test:</strong> p = ", format_p(likelihood_p), "</p>",
      "<p><strong>Wald test:</strong> p = ", format_p(wald_p), "</p>",
      "<p><strong>Score (log-rank) test:</strong> p = ", format_p(score_p), "</p>",
      "<p><strong>Interpretation of hazard ratios:</strong> values above 1 indicate higher hazard, while values below 1 indicate lower hazard relative to the reference level.</p>",
      top_effect,
      "</div>"
    ))
  })

  output$cox_note <- renderUI({
    HTML(
      paste0(
        "<div class='p-3'>",
        "<p><strong>Biostatistical note:</strong> unlike Kaplan-Meier curves and the log-rank test, the Cox model provides an adjusted association estimate after accounting for the selected covariates.</p>",
        "<p>Hazard ratios describe relative hazard, not absolute risk, and should not be interpreted as causal effects without an appropriate study design.</p>",
        "</div>"
      )
    )
  })

  output$ph_table <- renderDT({
    req(isTRUE(input$show_ph))
    ph <- tryCatch(
      cox.zph(cox_fit()),
      error = function(e) NULL
    )
    validate(need(!is.null(ph), "The proportional hazards check could not be computed for the current model. This can happen when the selected covariates create a nearly singular design matrix."))
    out <- data.frame(term = rownames(ph$table), ph$table, row.names = NULL, check.names = FALSE)
    if ("p" %in% names(out)) {
      out$p <- vapply(out$p, format_p, character(1))
    }
    datatable(out, options = list(dom = "t", scrollX = TRUE))
  })

  output$ph_global_p <- renderText({
    req(isTRUE(input$show_ph))
    ph <- tryCatch(
      cox.zph(cox_fit()),
      error = function(e) NULL
    )
    if (is.null(ph)) {
      return("Not available")
    }
    tbl <- ph$table
    if (!"GLOBAL" %in% rownames(tbl)) {
      return("NA")
    }
    format_p(tbl["GLOBAL", "p"])
  })

  output$ph_global_note <- renderText({
    req(isTRUE(input$show_ph))
    ph <- tryCatch(
      cox.zph(cox_fit()),
      error = function(e) NULL
    )
    if (is.null(ph)) {
      return("Unavailable")
    }
    tbl <- ph$table
    if (!"GLOBAL" %in% rownames(tbl)) {
      return("Not available")
    }
    p <- tbl["GLOBAL", "p"]
    if (is.na(p)) {
      "Not available"
    } else if (p < 0.05) {
      "Potential violation"
    } else {
      "No clear violation"
    }
  })

  output$ph_summary <- renderUI({
    req(isTRUE(input$show_ph))
    ph <- tryCatch(
      cox.zph(cox_fit()),
      error = function(e) NULL
    )
    if (is.null(ph)) {
      return(HTML(
        paste0(
          "<div class='p-3'><p>The proportional hazards assessment could not be computed for the current model. ",
          "This usually means the selected covariates include an identifier-like variable or create an almost singular design matrix. ",
          "Try removing high-cardinality covariates and rerun the Cox model.</p></div>"
        )
      ))
    }
    tbl <- ph$table
    if (!"GLOBAL" %in% rownames(tbl)) {
      return(HTML("<div class='p-3'><p>The global proportional hazards test is not available for this model.</p></div>"))
    }
    p <- tbl["GLOBAL", "p"]
    msg <- if (is.na(p)) {
      "The proportional hazards assessment could not be summarized for the current model."
    } else if (p < 0.05) {
      "The global proportional hazards test suggests that at least one covariate may violate the proportional hazards assumption, so the Cox model should be interpreted with caution."
    } else {
      "The global proportional hazards test does not suggest a strong violation of the proportional hazards assumption, so the Cox model appears reasonably consistent with the PH assumption."
    }
    HTML(paste0("<div class='p-3'><p>", msg, "</p></div>"))
  })

  output$download_cox <- downloadHandler(
    filename = function() {
      "cox_model_results.csv"
    },
    content = function(file) {
      write.csv(cox_results_table(), file, row.names = FALSE)
    }
  )

  output$download_clean_data <- downloadHandler(
    filename = function() {
      "analysis_dataset.csv"
    },
    content = function(file) {
      write.csv(analysis_data(), file, row.names = FALSE)
    }
  )
}

shinyApp(ui, server)
