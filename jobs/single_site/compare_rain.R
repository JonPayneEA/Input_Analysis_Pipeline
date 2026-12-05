# ============================================================ #
# Tool:         compare_rain
# Description:  Builds catchment rainfall from rain gauges several ways (the Thiessen weights
#               given, equal weights, multiquadric) and finds which best explains a river's
#               flow, judged from the data alone, before any model: the water balance, the
#               double-mass curve, how closely the river's quick response follows each series,
#               storms each missed, and how many gauges' worth of rain each average uses
# Flode Module: standalone; target reach.forcing
# Author:       pdmS7 contributors
# Created:      2026-11-24
# Tier:         1
# Modified:     2026-12-05 - output to the catchment's 1_rain: tables/, plots/, series/, cache/,
#               handoff.yml (was calibration_inputs.yml), settings_used.yml, and index.md
#               2026-11-30 - the comparison is compare_rain(settings); this script calls it
#               2026-11-30 - the data in moved into the package (R/rain_*.R), unchanged
#               2026-11-30 - the analysis moved into the package (R/rain_*.R), unchanged
#               2026-11-29 - the PET checked against Oudin's estimate from the temperature
#               2026-11-29 - where the flow's quality codes fall, by band and by year
#               2026-11-29 - the catchment area that would close the balance's gap
#               2026-11-29 - what each gauge adds: drop-one-gauge on the averages recommended
#               2026-11-29 - the rainfall factor's range from the balance, handed over
#               2026-11-28 - the mask periods and the rating band in calibration_inputs.yml
#               2026-11-28 - one product: summary.md is the report's marked blocks; the
#               settings as used written beside it; what goes to calibration reported
#               2026-11-28 - h19_season's monthly factors tested out of sample
#               2026-11-28 - calibration_inputs.yml, the hand-off to calibrate_site.R
#               2026-11-28 - the gauges' clocks checked against the radar over each
#               2026-11-28 - the settings read from rain.yml, not edited in the script
#               2026-11-27 - radar by season: why the raw radar sits apart from the gauges
#               2026-11-27 - events, not floods; events missed measured against the median
#                            series; event windows reported and plotted; plots reworked
#               2026-11-27 - the candidate's band source by source, from
#               reach.rate::rating_uncertainty(), with shared gauging error and structure
#               2026-11-27 - the candidate's bootstrap band: the refit test and a flow bound
#               2026-11-27 - a candidate rating fitted from the gaugings when they call for
#               one, written up for review, and the balance on its flow
#               2026-11-27 - whether the rating needs more work, flagged in the report
#               2026-11-27 - the stage from the flow station's WISKI ID alone; the gaugings
#               and the ratings as data frames, or file names
#               2026-11-27 - where the balance fails: rain, rating, a slow loss or gain, or a
#               change over time, with the flow record checked from stage by reach.rate
#               2026-11-26 - laid out one argument a line, with in-line comments
#               2026-11-26 - multiquadric scaled by a long-term average grid; the check
#               against it
#               2026-11-25 - H19 from the team's processed yearly extracts, in seconds
#               2026-11-25 - the gauges found by a search around the catchment's centroid
#               and downloaded with reach.io by default; the boundary from a shapefile;
#               Thiessen weights from the geometry when none are given
# Inputs:       The catchment boundary (a shapefile, GeoPackage or CSV of x and y); CSV files
#               of flow (m3/s) and potential evaporation, each a date-time column and a value
#               column; the rain gauges found and downloaded from the EA Hydrology API with
#               reach.io, or CSV files of your own; optionally Thiessen weights and other
#               catchment series
# Outputs:      The catchment's 1_rain folder: report.html, summary.md, handoff.yml for
#               calibrate_site.R, settings_used.yml, tables/, plots/ each with a note on how to
#               read it in the report, series/ with each average built, and cache/; and the
#               catchment's index.md
# Dependencies: pdmS7 (0.69.0 or later; 0.72.0 for 1_rain); sf for a shapefile and the
#               search; reach.io
#               to find and download the gauges; arrow (or nanoparquet) for the processed
#               H19 extracts, ncdf4 for the daily H19 files; reach.rate to check the flow
#               record from stage, gaugings and ratings
# ============================================================ #
#
# How to use it
#   1. Set up the catchment's folder, and fill in its rain.yml:
#        new_catchment("My_River")
#        file.edit("My_River/rain.yml")
#      Section 1 holds what every run needs: the catchment area, the time step, the flow and
#      evaporation files, and the catchment boundary (a shapefile is fine).
#   2. Run the script, from the catchment's folder (setwd("My_River")):
#        source(system.file("scripts", "compare_rain.R", package = "pdmS7"))
#      or, the same in one call, compare_rain("My_River").
#      or read the settings first, to look at them or change them in R:
#        rain_settings <- read_rain_settings("rain.yml")
#      The first run searches the EA Hydrology API for 15-minute rain gauges around the
#      catchment, lists them in 1_rain/tables/nearby_gauges.csv with a map,
#      1_rain/plots/nearby_gauges.png, and stops.
#   3. Choose the gauges from the list, put their WISKI IDs in gauge_ids in rain.yml, and run
#      again. Their rain is downloaded and the comparison runs. It takes a minute or two after
#      the download.
#   4. Read 1_rain/report.html (or summary.md). index.md in the catchment's folder says what
#      has been run.
#   With gauge files of your own instead, set gauge_source to files and fill in the gauges
#   list.

# What it does
#   First it builds the catchment averages from the gauges:
#     thiessen      the Thiessen weights given, or worked out from the gauges' positions and
#                   the boundary when none are given;
#     equal         the same gauges, weighted equally;
#     equal_all     every gauge listed, inside the catchment or not, weighted equally (only
#                   when some gauge has no Thiessen weight);
#     multiquadric  a smooth surface through every gauge, averaged over the catchment (with the
#                   positions and the boundary): the gauges only;
#     multiquadric_lta  the same, fitted to each gauge's rain as a share of its long-term
#                   average and scaled back by the grid (with lta_rain_file);
#     multiquadric_h19  the same surface through the gauges, with the radar's pattern between
#                   them (conditional merging): with H19 from radar_folder, at 15-minute steps;
#     ked_h19       kriging of the gauges with each step's radar as the drift: the same inputs.
#   Each is renormalised over the gauges reporting at each step. With the boundary it also
#   works out Thiessen weights from the geometry, to check those given.
#   Then every series (the averages, each gauge, and any other series given) is set against the
#   same flow, five ways. None needs a model, so the
#   comparison is not coloured by how well a model can make up for poor rain.
#     1. Gaps: how much of the record each series is missing.
#     2. Water balance: the runoff ratio (flow / rain) and the losses against potential
#        evaporation. A series that gives more flow than rain, or losses evaporation cannot
#        explain, has the wrong total.
#     3. Double-mass: each series' cumulative rain against the others'. A series whose curve
#        bends changed part way through (a gauge moved, replaced or failing).
#     4. Quick response: how closely the rise in river flow follows each series, and at what
#        lag. The series the river answers to best catches the storms that matter for events.
#     5. Event by event: on one common set of events, how often each series had less rain
#        than the event's quick flow (a storm it missed), and how steady each series' event
#        runoff ratios are. Good rain gives steady ratios; poor rain makes them jump about.
#     6. Weights (when the gauges and weights are given): how many gauges' worth of independent
#        rain each catchment average uses, how much of a single gauge's random error survives
#        into it, the single-gauge error the gauges' own disagreement suggests, and when gauges
#        dropping out left the average resting on fewer of them.
#   The ranking at the end puts the evidence together. It is a guide, not a verdict: read
#   the reasons, and look at the plots.

library(pdmS7)
library(data.table)

# The script is written for this pdmS7 or later: an older one lacks functions it uses, and
# would fail part way through.
if (utils::packageVersion("pdmS7") < "0.69.0") {
  stop("compare_rain.R needs pdmS7 0.69.0 or later; this is ",
       as.character(utils::packageVersion("pdmS7")),
       ". Update it with remotes::install_github(\"JonPayneEA/PDMS7\"), then restart R.",
       call. = FALSE)
}

# ---- Settings: read from rain.yml --------------------------------------------------------

# The settings live in a YAML file, not here: copy the template beside your data and fill it
# in. The script takes a rain_settings object already in the session (read with
# read_rain_settings(), perhaps changed in R), else reads settings_file, if set, else rain.yml
# in the working directory.
if (!exists("rain_settings")) {
  settings_path <- if (exists("settings_file")) settings_file else "rain.yml"
  if (!file.exists(settings_path)) {
    stop("No settings file ", normalizePath(settings_path, mustWork = FALSE), ". Copy the ",
         "template and fill it in:\n  file.copy(system.file(\"examples\", \"rain.yml\", ",
         "package = \"pdmS7\"), \"rain.yml\")",
         call. = FALSE)
  }
  rain_settings <- read_rain_settings(settings_path)
} else {
  # Settings read earlier: read the file again if it has changed since, so an edit to the file
  # is never lost to an old copy in the session.
  settings_path <- attr(rain_settings, "file")
  if (!is.null(settings_path) && file.exists(settings_path) &&
      !identical(file.mtime(settings_path), attr(rain_settings, "mtime"))) {
    message("The settings file has changed since rain_settings was read: reading it again ",
            "(changes made to rain_settings in R are dropped).")
    rain_settings <- read_rain_settings(settings_path)
  } else {
    rain_settings <- read_rain_settings(rain_settings)
  }
}
if (!is.null(attr(rain_settings, "file"))) {
  cat("Settings from ", attr(rain_settings, "file"), "\n", sep = "")
}

# ---- The comparison ----------------------------------------------------------------------

# compare_rain() runs it all and writes the output folder; the result holds every table, so
# rain_comparison$ranking and the rest can be read here too. The gauge search and the radar
# scan end the run early, with the list to choose from: printed, and the script stops there.
rain_comparison <- compare_rain(rain_settings)
if (!inherits(rain_comparison, "pdm_rain_comparison")) {
  print(rain_comparison)
  if (interactive()) invokeRestart("abort") else quit(save = "no")
}
