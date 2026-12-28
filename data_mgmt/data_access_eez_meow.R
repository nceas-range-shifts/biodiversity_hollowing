### Download and rasterize Marine Ecoregions of the World (MEOW)
###
### Purpose: get MEOW polygons via `mregions2`, save a lookup csv, and rasterize
###   eco_code to the analysis grid (Behrmann equal-area, 5 km). Rasterize in
###   WGS84 first and then reproject the raster; projecting the polygons
###   introduces problems.
### Inputs:  mregions2 'ecoregions' layer (network)
###          _data/mregions_2026/world_continents.gpkg (MANUAL download; see below)
### Outputs: _data/mregions_2026/meow_lookup.csv
###          _data/mregions_2026/meow_eco_code.tif
###          logs/stage_cache/eez_meow_{lookup,raster}.json (stage manifests)
### Manual inputs:
###   * meow_lookup_complete.csv: the mregions2 attribute table is incomplete;
###     download from https://hub.arcgis.com/datasets/dc74cc4bb3bd461a9b181ac441f5f5b1_6/about
###   * world_continents.gpkg: https://hub.arcgis.com/datasets/esri::world-continents/explore

# ⚙️ Settings ----
# ------------------------------------------------------------------------------
progress <- 'verbose'  ### 'verbose', 'terse', or 'quiet'
force    <- FALSE      ### TRUE ignores the stage cache and rebuilds
res_deg  <- 0.05       ### native AquaX resolution (deg)
res_behr <- 5000       ### Behrmann resolution (m)
behr_crs <- '+proj=cea +lat_ts=30 +lon_0=0 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs'

# 📦 Setup ----
# ------------------------------------------------------------------------------
library(tidyverse)
library(terra)
library(mregions2)
library(sf)
library(here)
source(here('scripts/common_fxns.R'))

meow_dir <- here('_data/mregions_2026')
dir.create(meow_dir, recursive = TRUE, showWarnings = FALSE)
lookup_f <- file.path(meow_dir, 'meow_lookup.csv')
meow_f   <- file.path(meow_dir, 'meow_eco_code.tif')
continents_gpkg <- file.path(meow_dir, 'world_continents.gpkg')

mpath_lookup <- here('logs/stage_cache/eez_meow_lookup.json')
mpath_raster <- here('logs/stage_cache/eez_meow_raster.json')
set_lookup   <- list(layer = 'ecoregions')
set_raster   <- list(layer = 'ecoregions', field = 'eco_code', res_deg = res_deg,
                     res_behr = res_behr, crs = behr_crs, method = 'near')

### adopt pre-existing outputs (made before manifests existed)
if(!force && !file.exists(mpath_lookup) && file.exists(lookup_f))
  .write_stage_manifest(mpath_lookup, set_lookup, adopted = TRUE, written = .timestamp())
if(!force && !file.exists(mpath_raster) && file.exists(meow_f))
  .write_stage_manifest(mpath_raster, set_raster, adopted = TRUE, written = .timestamp())

lookup_cached <- .stage_cached(mpath_lookup, set_lookup, lookup_f, force)
raster_cached <- .stage_cached(mpath_raster, set_raster, meow_f, force)

# 🌐 1. Download MEOW polygons (only if a stage needs them) ----
# ------------------------------------------------------------------------------
if(!lookup_cached || !raster_cached) {
  .progress_msg(progress, 'terse', '⬇️ meow: fetching ecoregions from mregions2')
  meow_sf <- mrp_get('ecoregions') |>
    mutate(eco_code = as.integer(eco_code))
}

# 📝 2. Lookup csv ----
# ------------------------------------------------------------------------------
if(lookup_cached) {
  .progress_msg(progress, 'terse', '✅ meow lookup: cached, skipping')
} else {
  meow_df <- st_drop_geometry(meow_sf)
  write_csv(meow_df, lookup_f)
  .write_stage_manifest(mpath_lookup, set_lookup, written = .timestamp())
  .progress_msg(progress, 'terse', '✅ meow lookup: wrote ', lookup_f, ' (', nrow(meow_df), ' rows)')
}

# 🗺️ 3. Rasterize, reproject, save ----
# ------------------------------------------------------------------------------
if(raster_cached) {
  .progress_msg(progress, 'terse', '✅ meow raster: cached, skipping')
} else {
  .progress_msg(progress, 'verbose', '🔬 building base and Behrmann template rasters')
  base_rast <- rast(ext(-180, 180, -90, 90), resolution = res_deg, crs = 'epsg:4326')
  behr_rast <- project(base_rast, y = behr_crs, res = res_behr)

  .progress_msg(progress, 'verbose', '🔬 rasterizing then reprojecting (nearest neighbor, categorical)')
  meow_r <- rasterize(meow_sf, base_rast, field = 'eco_code') |>
    project(behr_rast, method = 'near')

  ### write to a temp path then move, so a partial file is never mistaken for done
  tmp_f <- paste0(meow_f, '.part.tif')
  writeRaster(meow_r, tmp_f, overwrite = TRUE)
  file.rename(tmp_f, meow_f)
  .write_stage_manifest(mpath_raster, set_raster, written = .timestamp())
  .progress_msg(progress, 'terse', '✅ meow raster: wrote ', meow_f)
}

# 🧭 4. Check manual inputs ----
# ------------------------------------------------------------------------------
if(!file.exists(continents_gpkg)) stop('go download the continents geopackage! See header.')
if(!file.exists(file.path(meow_dir, 'meow_lookup_complete.csv')))
  .progress_msg(progress, 'terse', '⚠️ meow_lookup_complete.csv not found; download manually (see header)')
.progress_msg(progress, 'terse', '✅ manual inputs checked')
