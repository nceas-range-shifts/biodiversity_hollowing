### Download projected marine biomass outputs from ISIMIP3b
###
### Purpose: select ISIMIP3b NetCDFs (historical + SSP5-8.5, `nat` socio-econ
###   scenario, non-log biomass variables) from a manually saved file list, then
###   download them.
### Data portal: https://data.isimip.org/search/tree/ISIMIP3b
### Inputs:  _data/isimip_2026/filelist.txt (MANUAL; urls captured from the
###          portal search tree across all variables and models)
### Outputs: _data/isimip_2026/scenario_files.csv
###          _data/isimip_2026/rasts/*.nc
###          logs/stage_cache/isimip_{select,download}.json (stage manifests)
### Filename identifiers:
###   model (apecosm, boats, dbpm, ecoocean, feisty, zoomss); climate driver
###   (gfdl-esm4, ipsl-cm6a-lr); bias correction (all nobasd); climate scenario
###   (historical, picontrol, ssp126, ssp585); socio-econ (2015soc-from-histsoc,
###   histsoc, nat); sensitivity (all default); variable (b biomass, d demersal,
###   p pelagic, t total, c consumer biomass or catch); region (all global);
###   timestep (annual, monthly); start/end year.
### Note: make sure the outputs are in .gitignore.

# ⚙️ Settings ----
# ------------------------------------------------------------------------------
progress  <- 'verbose'  ### 'verbose', 'terse', or 'quiet'
force     <- FALSE      ### TRUE ignores the stage cache and redownloads
climate_scenarios  <- c('historical', 'ssp585')
socioecon_scenario <- 'nat'
drop_var_pattern   <- 'log10'  ### non-log biomass is always available
options(timeout = max(300, getOption('timeout')))  ### big files

# 📦 Setup ----
# ------------------------------------------------------------------------------
library(tidyverse)
library(here)
source(here('scripts/common_fxns.R'))

isimip_dir  <- here('_data/isimip_2026')
filelist_f  <- file.path(isimip_dir, 'filelist.txt')
selected_f  <- file.path(isimip_dir, 'scenario_files.csv')
data_dir    <- file.path(isimip_dir, 'rasts')
if(!file.exists(filelist_f)) stop('Missing manual input: ', filelist_f)

# 🔎 1. Select files ----
# ------------------------------------------------------------------------------
### settings include the file list's md5, so a changed list invalidates the cache
mpath_sel <- here('logs/stage_cache/isimip_select.json')
set_sel   <- list(filelist_md5 = unname(tools::md5sum(filelist_f)),
                  climate_scenarios = climate_scenarios,
                  socioecon_scenario = socioecon_scenario,
                  drop_var_pattern = drop_var_pattern)

if(!force && !file.exists(mpath_sel) && file.exists(selected_f))
  .write_stage_manifest(mpath_sel, set_sel, adopted = TRUE, written = .timestamp())

if(.stage_cached(mpath_sel, set_sel, selected_f, force)) {
  .progress_msg(progress, 'terse', '✅ select: cached, reading ', selected_f)
  scenario_files_df <- read_csv(selected_f, show_col_types = FALSE)
} else {
  filelist_all <- read_lines(filelist_f)

  filelist_df <- data.frame(f = filelist_all) |>
    mutate(basename = basename(f)) |>
    separate_wider_delim(cols = basename, delim = '_',
                         names = c('model', 'climate_driver', 'bias_correction',
                                   'climate_scenario', 'socioecon_scenario',
                                   'sensitivity_scenario', 'variable', 'region',
                                   'timestep', 'year_start', 'year_end'),
                         cols_remove = FALSE)
  .progress_msg(progress, 'verbose', '🔬 ', nrow(filelist_df), ' files in file list')
  if(progress == 'verbose') print(table(filelist_df$climate_scenario, filelist_df$year_start))

  scenario_files_df <- filelist_df |>
    filter(climate_scenario %in% climate_scenarios) |>
    filter(socioecon_scenario == !!socioecon_scenario) |>
    filter(!str_detect(variable, drop_var_pattern))
  if(progress == 'verbose') print(table(scenario_files_df$variable, scenario_files_df$model))

  write_csv(scenario_files_df, selected_f)
  .write_stage_manifest(mpath_sel, set_sel, written = .timestamp())
  .progress_msg(progress, 'terse', '✅ select: ', nrow(scenario_files_df), ' files selected -> ', selected_f)
}

# ⬇️ 2. Download NetCDFs ----
# ------------------------------------------------------------------------------
dir.create(data_dir, recursive = TRUE, showWarnings = FALSE)
file_df <- scenario_files_df |>
  select(source = f) |>
  mutate(dest = file.path(data_dir, basename(source)))

mpath_dl <- here('logs/stage_cache/isimip_download.json')
set_dl   <- list(sources = file_df$source)

### adopt a fully downloaded set made before manifests existed
if(!force && !file.exists(mpath_dl) && all(file.exists(file_df$dest)))
  .write_stage_manifest(mpath_dl, set_dl, adopted = TRUE, written = .timestamp())

if(.stage_cached(mpath_dl, set_dl, file_df$dest, force)) {
  .progress_msg(progress, 'terse', '✅ download: all ', nrow(file_df), ' files cached, skipping')
} else {
  n_fail <- 0
  for(i in seq_len(nrow(file_df))) {
    src <- file_df$source[i]
    dst <- file_df$dest[i]
    if(!force && file.exists(dst)) {
      .progress_msg(progress, 'verbose', '⏭️ [', i, '/', nrow(file_df), '] exists: ', basename(dst))
      next()
    }
    .progress_msg(progress, 'terse', '⬇️ [', i, '/', nrow(file_df), '] ', basename(dst))
    ### download to a temp path then move, so a partial file is never mistaken for done
    tmp <- paste0(dst, '.part')
    ok <- tryCatch(download.file(src, tmp, mode = 'wb') == 0,
                   error = function(e) {
                     .progress_msg(progress, 'terse', '⚠️ failed: ', basename(dst), ' - ', conditionMessage(e))
                     FALSE
                   })
    if(ok) file.rename(tmp, dst) else {
      unlink(tmp)
      n_fail <- n_fail + 1
    }
  }
  ### manifest only if everything arrived, so a rerun retries the failures
  if(n_fail == 0) {
    .write_stage_manifest(mpath_dl, set_dl, written = .timestamp())
    .progress_msg(progress, 'terse', '✅ download: complete')
  } else {
    .progress_msg(progress, 'terse', '⚠️ download: ', n_fail, ' files failed; rerun to retry')
  }
}
