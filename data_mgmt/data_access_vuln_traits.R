### Download species vulnerability scores from KNB
###
### Purpose: download and unzip the species vulnerability framework scores
###   (Butt et al. 2022; O'Hara et al. 2024). The per-species traits zip
###   (spp_vuln_framework_traits.zip, urn:uuid:b04c2ef1-7e75-4cd7-977f-56710fc57a9c)
###   is NOT downloaded: no pipeline script reads it. Re-add if needed.
### Source: https://knb.ecoinformatics.org/view/doi:10.5063/F1QC0211
### Inputs:  remote zip (URL in Settings)
### Outputs: _data/ohara_2024/spp_vuln_framework_scores/
###          logs/stage_cache/vuln_traits_scores.json (stage manifest)
### Note: make sure the outputs are in .gitignore.

# ⚙️ Settings ----
# ------------------------------------------------------------------------------
progress <- 'verbose'  ### 'verbose', 'terse', or 'quiet'
force    <- FALSE      ### TRUE ignores the stage cache and redownloads
vuln_url <- 'https://knb.ecoinformatics.org/knb/d1/mn/v2/object/urn%3Auuid%3A614cd599-78eb-4e6b-905e-e68a2b2a0489'

# 📦 Setup ----
# ------------------------------------------------------------------------------
library(here)
source(here('scripts/common_fxns.R'))

ohara_dir  <- here('_data/ohara_2024')
vuln_dir   <- file.path(ohara_dir, 'spp_vuln_framework_scores')
dir.create(ohara_dir, recursive = TRUE, showWarnings = FALSE)

# 📊 1. Vulnerability scores ----
# ------------------------------------------------------------------------------
mpath    <- here('logs/stage_cache/vuln_traits_scores.json')
settings <- list(url = vuln_url)

if(!force && !file.exists(mpath) && dir.exists(vuln_dir)) {
  .progress_msg(progress, 'terse', '📎 Scores folder exists without a manifest; adopting')
  .write_stage_manifest(mpath, settings, adopted = TRUE, written = .timestamp())
}

if(.stage_cached(mpath, settings, vuln_dir, force)) {
  .progress_msg(progress, 'terse', '✅ scores: cached, skipping')
} else {
  .progress_msg(progress, 'terse', '⬇️ scores: downloading')
  destfile <- here('logs/vuln.zip')
  ensure_parent_dir(destfile)
  download.file(vuln_url, destfile, mode = 'wb')
  unzip(destfile, exdir = ohara_dir)
  file.remove(destfile)
  .write_stage_manifest(mpath, settings, written = .timestamp())
  .progress_msg(progress, 'terse', '✅ scores: wrote ', vuln_dir)
}

# 🧹 2. Remove macOS zip cruft ----
# ------------------------------------------------------------------------------
cruft <- list.files(ohara_dir, recursive = TRUE, include.dirs = TRUE,
                    full.names = TRUE, pattern = '^\\.DS|^__MAC')
.progress_msg(progress, 'verbose', '🧹 removing ', length(cruft), ' cruft files/dirs')
unlink(cruft, recursive = TRUE)
