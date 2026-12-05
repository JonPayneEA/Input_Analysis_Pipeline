# ============================================================ #
# Tool:         calibrate_site
# Description:  A starter for calibrating one site from a YAML settings file, for someone new
#               to R and the PDM: checks the record, calibrates with the protocol settled on
#               CAMELS-GB, draws the diagnostics and tests how errors in the rain and
#               evaporation carry into the flow, one module each
# Flode Module: standalone; target reach.hydro
# Author:       pdmS7 contributors
# Created:      2026-11-24
# Modified:     2026-12-05 - with calibration_mode: manual it stops after registering the
#               data, for calibration_app(); run again once a candidate is proposed
#               2026-12-05 - the four steps are the functions check_record(),
#               calibrate_site(), diagnose_site() and input_uncertainty(), each writing its
#               module (3_checks to 6_uncertainty) with a report; the script only calls them
#               2026-11-30 - a warning threshold never crossed in validation no longer
#               stops the lead-time step
#               2026-11-29 - the mask, tolerance and decisions from scoring_inputs()
#               2026-11-28 - the rain from the rain comparison's calibration_inputs.yml
#               2026-11-24 - First version
# Tier:         1
# Inputs:       A settings file like inst/examples/site.yml, and the CSV files it names
# Outputs:      In the folder output: names (by default the settings file's own): 3_checks,
#               4_calibration (with the calibration project), 5_diagnostics and 6_uncertainty,
#               each with report.html, summary.md, handoff.yml, tables/ and plots/
# Dependencies: pdmS7 (0.74.1 or later)
# ============================================================ #
#
# How to run it
#   1. Set up a folder, put the CSV files in its data folder, and fill in section 1 of its
#      site.yml:
#        library(pdmS7)
#        new_site("My_River")
#      To practise first on made-up data, ready to run: new_site("Practice", practice = TRUE)
#   2. Load the settings into R, look at them, and run this script:
#        settings <- read_site_settings("My_River/site.yml")
#        settings
#        source(system.file("scripts", "calibrate_site.R", package = "pdmS7"))
#      Change a setting in R as in the file, such as settings$effort <- "quick", and run the
#      script again. Without a settings object it asks for the file; from a terminal:
#        Rscript calibrate_site.R my_site.yml
#   3. Read each module's report.html (or summary.md), in order. Each plot's note under it
#      says what it shows, what good looks like and what should worry you. The results stay
#      in the R session too: checks, calibration, diagnostics and uncertainty.
#
# The steps, each a function that can be run alone
#   check_record()       3_checks: the data lined up and checked; the water balance year by
#                        year, the first check on the rain; each flood's quick flow against
#                        its rain; how the river drains in dry weather; with single gauges,
#                        which one the river answers to
#   (the first run stops here: read the report, then set stop_after_checks: false)
#   (with calibration_mode: manual, calibrate_site() registers the data and stops: calibrate
#   by hand in calibration_app(), propose a candidate, then run the script again)
#   calibrate_site()     4_calibration: the structure chosen on the record, then a staged
#                        search: water balance and slow stores first, then the fast response,
#                        a polish that weighs high and low flows fairly, and the largest floods
#   diagnose_site()      5_diagnostics: hydrographs, flow duration, residuals, parameters
#                        against their limits, the largest floods' peaks and timing, and, with
#                        effort standard or thorough, which parameters the record determines
#                        and how well the model forecasts. Then floods and warnings, the
#                        seasons, the recessions, and similar catchments
#   input_uncertainty()  6_uncertainty: how far the flow moves when the rain or the
#                        evaporation is 10% out; a band of flows from storm-by-storm rain
#                        errors; with effort thorough, a band from parameter uncertainty

suppressPackageStartupMessages(library(pdmS7))
stopifnot(utils::packageVersion("pdmS7") >= "0.74.1")

# Settings already in the session, from settings <- read_site_settings("my_site.yml"), are
# used, checked again in case they were changed. Otherwise the file named on the command
# line, or in PDM_SITE_CONFIG, or chosen when asked.
if (exists("settings", inherits = FALSE) && inherits(settings, "pdm_site_settings")) {
  settings <- read_site_settings(settings)
} else {
  settings_file <- commandArgs(trailingOnly = TRUE)[1]
  if (is.na(settings_file)) settings_file <- Sys.getenv("PDM_SITE_CONFIG")
  if (!nzchar(settings_file) && interactive()) settings_file <- file.choose()
  if (!nzchar(settings_file) || !file.exists(settings_file)) {
    stop("No settings. Set up a folder with new_site(\"My_River\"), put the data in it and ",
         "fill in its site.yml, then settings <- read_site_settings(\"My_River/site.yml\") ",
         "and run this again. To practise first: new_site(\"Practice\", practice = TRUE).",
         call. = FALSE)
  }
  settings <- read_site_settings(settings_file)
}

checks <- check_record(settings)
if (settings$stop_after_checks) {
  message("The checks are in ", file.path(settings$output, "3_checks"), ". Read report.html ",
          "there; if the record looks sound, settings$stop_after_checks <- FALSE and run the ",
          "script again to calibrate.")
} else {
  calibration <- calibrate_site(settings)
  if (is.null(calibration$model)) {
    message("No candidate yet. Calibrate by hand in calibration_app(\"", settings$home,
            "\"), propose the best run as the candidate, then run the script again.")
  } else {
    diagnostics <- diagnose_site(settings)
    uncertainty <- input_uncertainty(settings)
    message("Done. Read the reports in ", settings$output, ": 3_checks, 4_calibration, ",
          "5_diagnostics and 6_uncertainty. The results are also in this session: checks, ",
          "calibration, diagnostics and uncertainty; for example ",
          "plot(diagnostics$series, type = \"hydrograph\", period = \"validation\").")
  }
}
