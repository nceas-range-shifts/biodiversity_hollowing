# `_output/spp_turnover_maps/`

Species richness, turnover, and community-change outputs (incl. `turnover_by_taxon/`).

Script: `scripts/1_map_community_change.qmd`

## Data dictionary

Applies to the per-taxon parquet files (`turnover_by_taxon/tx_turnover_<taxon>.parquet`) and the combined `all_spp_community_change.parquet`. Long format: one row per grid cell and `stat`. Cells with no species present in any scenario are absent (no row), not zero.

| Column | Type | Description |
|---|---|---|
| `stat` | character | `extirpation` (present in current, absent in scenario), `colonization` (absent in current, present in scenario), `persistence` (present in both), or `ssi` (turnover similarity, see below) |
| `row` | integer | Grid row, 1 = northmost (lat 90 to 89.95), 1 to 3600 |
| `col` | integer | Grid column, 1 = westmost (lon -180 to -179.95), 1 to 7200 |
| `rcp45_2050` | numeric | Value of `stat` for the RCP4.5 2050 scenario: a species count (integer-valued) for the three count stats, SSI for `ssi` |
| `rcp85_2050` | numeric | Same, for the RCP8.5 2050 scenario |

- Present = SDM value at or above the species' threshold (`cutoff`); below-threshold or missing counts as absent. The baseline is the `current` scenario.
- SSI = 2a / (2a + b + c), with a = persistence, b = extirpation, c = colonization. It ranges 0 to 1; turnover = 1 - SSI. SSI is `NaN` where a + b + c = 0 (no species present).
- Grid: global lon-lat, 0.05 degree, EPSG:4326 (WGS84). Convert to cell-center coordinates with `rc_to_xy()` in `scripts/common_fxns.R`.
- Rasters (`.tif`) are reprojected from this grid to Behrmann equal-area at 5 km (`+proj=cea +lat_ts=30 ...`); see the script for layers.
- Source: AquaX SDMs (Reygondeau et al. 2026), `current`, `rcp45_2050`, `rcp85_2050`.
