# `_output/fe_turnover_maps/`

Functional entity (FE) richness, turnover, and community-change outputs (incl. `turnover_by_fe/`).

Script: `scripts/2_map_functional_change.qmd`

## Data dictionary

Applies to the per-FE parquet files (`turnover_by_fe/`) and the combined `all_fe_community_change.parquet`. Same long format as `_output/spp_turnover_maps/`: one row per grid cell and `stat`; cells with no species present in any scenario are absent, not zero.

| Column | Type | Description |
|---|---|---|
| `stat` | character | `extirpation`, `colonization`, `persistence`, or `ssi` |
| `row` | integer | Grid row, 1 = northmost (lat 90 to 89.95), 1 to 3600 |
| `col` | integer | Grid column, 1 = westmost (lon -180 to -179.95), 1 to 7200 |
| `rcp45_2050` | numeric | Value of `stat` for RCP4.5 2050 |
| `rcp85_2050` | numeric | Value of `stat` for RCP8.5 2050 |

- Per-FE files: counts are numbers of species in that FE. In `all_fe_community_change.parquet`, counts are numbers of functional entities: an FE is present in a cell if at least one of its species is, and it is classified against `current` the same way as species.
- SSI = 2a / (2a + b + c); `NaN` where a + b + c = 0. Turnover = 1 - SSI.
- The FE and species richness tables (`nspp`/`nfe` parquet files written by script 2) are wide, with `row`, `col` and `nspp_*` or `nfe_*` columns for `current`, `rcp45_2050` and `rcp85_2050`.
- Grid: global lon-lat, 0.05 degree, EPSG:4326. Rasters (`.tif`) are reprojected to Behrmann equal-area at 5 km.
