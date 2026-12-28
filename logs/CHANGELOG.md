
## <2026-12-28 11:59 PST> — data_mgmt qmd -> R scripts with progress + stage cache
- Archived `data_mgmt/data_access_*.qmd` (5 files) to `archive/data_mgmt/`.
- New `data_mgmt/data_access_*.R` (same names, .R extension) with `progress`/`force` settings, `.progress_msg()` messages and `.stage_cached()`/`.write_stage_manifest()` checks; manifests in `logs/stage_cache/`.
- Added `ensure_parent_dir()` to `scripts/common_fxns.R` (was called by `.write_stage_manifest()` but undefined).
- Updated script references in README.md, AGENTS.md, _data READMEs.

## <2026-12-28 12:26 PST> — dropped traits download; fixed stage cache comparison
- `data_mgmt/data_access_vuln_traits.R`: removed the `spp_vuln_framework_traits` download (unused by any script); scores only.
- `scripts/common_fxns.R`: `.stage_cached()` now compares settings with `all.equal()` (JSON round-trip turned doubles into integers, so `identical()` always failed); `.progress_msg()` timestamps; added `.timestamp()`, `ensure_parent_dir()`.
- Copied GEBCO, ISIMIP (104 selected files) and mregions data from ../chi_shifts/_data; adopted via manifests.

## 2026-12-28 13:14 PST — stage caching in ms_fig1, ms_fig2, ms_fig4
- Replaced every `file.exists()` check (including three previously commented-out ones) with `.stage_cached()`/`.write_stage_manifest()`; manifests in `logs/stage_cache/ms_figs/`, keyed on input file size/mtime (new `.file_stamp()` in `scripts/common_fxns.R`). New `force_figs` setting in each script.
- ms_fig4: class breaks (`biomass_thresh`, `turn_breaks`) moved above the cached block and included in the cache settings.
- ms_fig3 and the final fig4 assembly were not cached (no prior check; plotting code spans chunks).
