### Download GEBCO bathymetry and aggregate to 0.05 degrees
###
### Purpose: download GEBCO 2026 sub-ice topo/bathy grid (15 arcsec, ~7 GB
###   unzipped), aggregate by a factor of 12 to 0.05 deg, and delete the raw file.
### Source: GEBCO Compilation Group (2026). GEBCO 2026 Grid (sub-ice topo/bathy).
###   https://www.gebco.net/data-products/gridded-bathymetry-data#global
### Inputs:  remote zip (URL in Settings)
### Outputs: _data/gebco_2026/GEBCO_2026_sub_ice_0.05.nc
###          logs/stage_cache/bathymetry.json (stage manifest)
### Note: make sure the outputs are in .gitignore.

# ⚙️ Settings ----
# ------------------------------------------------------------------------------
progress <- 'verbose'  ### 'verbose', 'terse', or 'quiet'
force    <- FALSE      ### TRUE ignores the stage cache and redownloads
src_url  <- 'https://dap.ceda.ac.uk/bodc/gebco/global/gebco_2026/sub_ice_topography_bathymetry/netcdf/GEBCO_2026_sub_ice.zip?download=1'
agg_fact <- 12         ### 15 arcsec (0.00416667 deg) x 12 = 0.05 deg
options(timeout = max(3600, getOption('timeout')))  ### big file

# 📦 Setup ----
# ------------------------------------------------------------------------------
library(terra)
library(here)
source(here('scripts/common_fxns.R'))

gebco_dir <- here('_data/gebco_2026')
local_f   <- file.path(gebco_dir, 'GEBCO_2026_sub_ice_0.05.nc')
raw_f     <- file.path(gebco_dir, 'GEBCO_2026_sub_ice.nc')
mpath     <- here('logs/stage_cache/bathymetry.json')
settings  <- list(src_url = src_url, agg_fact = agg_fact)

# 🌊 1. Download, aggregate, save ----
# ------------------------------------------------------------------------------
### adopt a pre-existing output (made before manifests existed) rather than
### re-pulling 7 GB
if(!force && !file.exists(mpath) && file.exists(local_f)) {
  .progress_msg(progress, 'terse', '📎 Output exists without a manifest; adopting: ', local_f)
  .write_stage_manifest(mpath, settings, adopted = TRUE, written = .timestamp())
}

if(.stage_cached(mpath, settings, local_f, force)) {
  .progress_msg(progress, 'terse', '✅ bathymetry: cached, skipping')
} else {
  .progress_msg(progress, 'terse', '⬇️ bathymetry: downloading GEBCO zip (large)')
  dir.create(gebco_dir, recursive = TRUE, showWarnings = FALSE)
  destfile <- here('logs/gebco.zip')  ### scratch location, kept out of project root
  download.file(src_url, destfile, mode = 'wb')

  .progress_msg(progress, 'verbose', '📦 unzipping')
  unzip(destfile, exdir = gebco_dir)
  file.remove(destfile)

  .progress_msg(progress, 'verbose', '🔬 aggregating by factor ', agg_fact)
  r_raw <- rast(raw_f)
  r1 <- aggregate(r_raw, agg_fact)

  ### write to a temp path then move, so a partial file is never mistaken for done
  tmp_f <- paste0(local_f, '.part.nc')
  writeRaster(r1, tmp_f, overwrite = TRUE)
  file.rename(tmp_f, local_f)
  unlink(raw_f) ### 7 GB file!

  .write_stage_manifest(mpath, settings, written = .timestamp())
  .progress_msg(progress, 'terse', '✅ bathymetry: wrote ', local_f)
}
