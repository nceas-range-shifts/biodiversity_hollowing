# `_data/ohara_2024/` — Species Vulnerability Traits and Functional Entity Traits

## Scripts
- `data_mgmt/data_access_vuln_traits.R` — downloads vulnerability framework scores from KNB (skips if the folder already exists)
- `data_mgmt/data_access_funct_entities.R` — assembles functional entity trait table

## Contents
- `spp_vuln_framework_scores/` — aggregated vulnerability scores per species and stressor (read by `get_spp_vuln()`; required by `scripts/1_map_community_change.qmd`)
- `spp_vuln_framework_traits/` — per-species vulnerability trait values; not downloaded (no pipeline script uses it; see the header of `data_access_vuln_traits.R` for the KNB link)
- `funct_entity_traits/` — combined trait table used to assign species to functional entities:
  - `fe_spp_traits.csv` — length, trophic level, mobility, water column position, age at maturity, fecundity per species (with AphiaID)

## Source / URL

Vulnerability traits and scores hosted at KNB:
https://knb.ecoinformatics.org/view/doi:10.5063/F1QC0211

Functional entity traits sourced from GitHub:
https://github.com/mapping-marine-spp-vuln/spp_vuln_mapping/tree/main/_data/traits_grouping

Species name/AphiaID update table:
https://raw.githubusercontent.com/mapping-marine-spp-vuln/spp_vuln_framework/refs/heads/master/update/update_sciname_aphia.csv

## Citation
O'Hara, C. C., et al. (2024). Cumulative human impacts on global marine fauna highlight risk to biological and functional diversity. *PLOS ONE*, 19(9), e0309788. https://doi.org/10.1371/journal.pone.0309788

Butt, N., et al. (2022). A trait-based framework for assessing the vulnerability of marine species to human impacts. *Ecosphere*, 13(2), e3919. https://doi.org/10.1002/ecs2.3919
