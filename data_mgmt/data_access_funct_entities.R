### Download and assemble functional entity traits
###
### Purpose: download per-species functional trait tables, resolve duplicate
###   entries, update species names to WoRMS accepted names / AphiaIDs, and
###   combine into one trait table (body length, trophic level, mobility, water
###   column position, age at maturity, fecundity).
### Based on: O'Hara et al. (2024) PLOS ONE 19(9): e0309788.
###   https://doi.org/10.1371/journal.pone.0309788
### Inputs (remote):
###   traits: https://github.com/mapping-marine-spp-vuln/spp_vuln_mapping/tree/main/_data/traits_grouping
###   names:  https://github.com/mapping-marine-spp-vuln/spp_vuln_framework (update/update_sciname_aphia.csv)
### Outputs: _data/ohara_2024/funct_entity_traits/fe_spp_traits.csv
###          logs/stage_cache/funct_entities.json (stage manifest)
### Note: make sure the outputs are in .gitignore.

# ⚙️ Settings ----
# ------------------------------------------------------------------------------
progress <- 'verbose'  ### 'verbose', 'terse', or 'quiet'
force    <- FALSE      ### TRUE ignores the stage cache and rebuilds
traits_base <- 'https://raw.githubusercontent.com/mapping-marine-spp-vuln/spp_vuln_mapping/refs/heads/main/_data/traits_grouping'
trait_files <- c(len   = 'trait_length_cm.csv',
                 mob   = 'trait_mobility.csv',
                 repr  = 'trait_reproduction.csv',
                 troph = 'trait_trophic_level.csv',
                 wcol  = 'trait_water_col_position.csv')
aphia_url <- 'https://raw.githubusercontent.com/mapping-marine-spp-vuln/spp_vuln_framework/refs/heads/master/update/update_sciname_aphia.csv'

# 📦 Setup ----
# ------------------------------------------------------------------------------
library(tidyverse)
library(here)
source(here('scripts/common_fxns.R'))

out_f    <- here('_data/ohara_2024/funct_entity_traits/fe_spp_traits.csv')
mpath    <- here('logs/stage_cache/funct_entities.json')
settings <- list(traits_base = traits_base, trait_files = unname(trait_files),
                 aphia_url = aphia_url)

### adopt a pre-existing output (made before manifests existed)
if(!force && !file.exists(mpath) && file.exists(out_f))
  .write_stage_manifest(mpath, settings, adopted = TRUE, written = .timestamp())

if(.stage_cached(mpath, settings, out_f, force)) {
  .progress_msg(progress, 'terse', '✅ fe traits: cached, skipping')
} else {

  # ⬇️ 1. Load traits data ----
  # ----------------------------------------------------------------------------
  .progress_msg(progress, 'terse', '⬇️ fe traits: reading trait tables')
  fe <- map(trait_files, \(f) read_csv(file.path(traits_base, f), show_col_types = FALSE))
  fe_len <- fe$len; fe_mob <- fe$mob; fe_repr <- fe$repr
  fe_troph <- fe$troph; fe_wcol <- fe$wcol

  # 🏷️ 2. Species names with updated WoRMS accepted names / Aphia ID ----
  # ----------------------------------------------------------------------------
  all_spp_vec <- c(fe_len$species, fe_mob$species, fe_repr$species,
                   fe_troph$species, fe_wcol$species) %>%
    unique() %>% sort()

  spp_vuln_aphia <- read_csv(aphia_url, show_col_types = FALSE) %>%
    filter(!is.na(aphia_id))

  spp_trait_match <- data.frame(sciname_fe = all_spp_vec) %>%
    inner_join(spp_vuln_aphia, by = c('sciname_fe' = 'sciname'))
  .progress_msg(progress, 'verbose', '🔬 ', length(all_spp_vec), ' species in trait tables; ',
      nrow(spp_trait_match), ' matched to an AphiaID')

  # 🧹 3. Deal with duplicate entries (e.g., multiple FishBase values) ----
  # ----------------------------------------------------------------------------
  resolve_numeric_dupes <- function(df) {
    df_dupes <- df %>%
      janitor::get_dupes(species, trait) %>%
      summarize(.by = c(species, trait),
                sd = sd(value), value = mean(value))
    df_out <- df %>%
      filter(!species %in% df_dupes$species) %>%
      bind_rows(df_dupes)
  }

  fe_len1 <- resolve_numeric_dupes(fe_len) %>% rename(length_cm = value, sd_len = sd)
  fe_trp1 <- resolve_numeric_dupes(fe_troph) %>% rename(troph = value, sd_trp = sd)

  mob_dupes <- janitor::get_dupes(fe_mob, species)
  ### duplicate mobility bins ok for now; collect into one obs

  resolve_chr_dupes <- function(df) {
    df_dupes <- df %>%
      janitor::get_dupes(species, trait) %>%
      summarize(.by = c(species, trait),
                value = paste0(sort(unique(value)), collapse = ';'))
    df_out <- df %>%
      filter(!species %in% df_dupes$species) %>%
      bind_rows(df_dupes)
  }
  fe_mob1 <- resolve_chr_dupes(fe_mob) %>% rename(adult_mob = value, sd_mob = sd)

  fe_wcol1 <- resolve_chr_dupes(fe_wcol) %>%
    rename(wcol_pos = value) %>% select(-source)
  ### no duplicates found

  ### drop numeric value column and allow for duplicate age_mat and fec bins
  fe_age_mat1 <- fe_repr %>%
    filter(trait == 'age_mat') %>%
    select(-source, -val_num) %>%
    resolve_chr_dupes() %>%
    rename(age_mat = value)

  fe_fec1 <- fe_repr %>%
    filter(trait == 'fec') %>%
    select(-source, -val_num) %>%
    resolve_chr_dupes() %>%
    rename(fec = value)

  # 🔗 4. Combine, update names, save ----
  # ----------------------------------------------------------------------------
  fe_df <- fe_len1 %>%
    full_join(fe_trp1, by = 'species') %>%
    full_join(fe_mob1, by = 'species') %>%
    full_join(fe_wcol1, by = 'species') %>%
    full_join(fe_age_mat1, by = 'species') %>%
    full_join(fe_fec1, by = 'species') %>%
    select(-starts_with(c('trait', 'nspp', 'gf_level'))) %>%
    inner_join(spp_trait_match, by = c('species' = 'sciname_fe')) %>%
    select(-species, sciname = valid_sciname)

  ensure_parent_dir(out_f)
  write_csv(fe_df, out_f)
  .write_stage_manifest(mpath, settings, written = .timestamp())
  .progress_msg(progress, 'terse', '✅ fe traits: wrote ', out_f, ' (', nrow(fe_df), ' rows)')
}
