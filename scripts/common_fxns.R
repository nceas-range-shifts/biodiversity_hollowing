here_aquax <- function(f = '', ...) {
  ### create file path to AquaX data dir for project
  f <- paste(f, ..., sep = '/')
  f <- stringr::str_replace_all(f, '\\/+', '/')
  f_anx <- sprintf('/home/shares/data-aquax/%s', f)
  return(f_anx)
}

get_aquax_meta <- function(meta = 'META_02122025.Rdata', sdm = TRUE) {
  load(here_aquax(meta))
  meta_clean <- META %>%
    janitor::clean_names()
  if(sdm) meta_clean <- meta_clean %>%
    filter(sdm == 'SDM')
  return(meta_clean)
}

get_spp_vuln <- function() {
  ### run data mgmt scripts first!
  vuln_dir <- here::here('_data/ohara_2024/spp_vuln_framework_scores')
  junction_df <- data.table::fread(file.path(vuln_dir, 'spp_vuln_junction.csv'))
  taxa_df     <- data.table::fread(file.path(vuln_dir, 'spp_vuln_taxa_lookup.csv'))
  stressor_df <- data.table::fread(file.path(vuln_dir, 'spp_vuln_stressor_lookup.csv'))
  df <- junction_df %>%
    left_join(taxa_df, by = 'aphia_id') %>%
    left_join(stressor_df, by = 'vuln_str_id') %>%
     select(-vuln_str_id)
  return(df)
}

get_sdm <- function(aphia_id,
                    scenario = c('Current',
                                  'RCP26_2050', 'RCP26_2100',
                                  'RCP45_2050', 'RCP45_2100',
                                  'RCP85_2050', 'RCP85_2100'),
                    rowrange = NULL,     ### one or two numeric values for grid row (1 = northmost)
                    colrange = NULL,     ### one or two numeric values for grid col (1 = westmost)
                    apply_thresh = TRUE,
                    batch_size = 1000,   ### files per duckdb query - tune on server
                    threads = 60,        ### cap duckdb worker threads - shared server!
                    memory_limit = '300GB') { ### cap duckdb memory - shared server!
  ### sdm_by_rc files carry integer `row` and `col` (1-indexed, row 1 = north,
  ### col 1 = west, on the 0.05 deg global grid - 7200 cols, 3600 rows)
  filestem <- here_aquax('sdm_by_rc/FINAL_EMSDM_EMMEAN_SP_%s.parquet')
  all_files <- sprintf(filestem, aphia_id)

  batches <- split(all_files, ceiling(seq_along(all_files) / batch_size))

  con <- duckdb::dbConnect(duckdb::duckdb())
  if(!is.null(threads)) {
    DBI::dbExecute(con, sprintf('SET threads=%d;', threads))
  }
  if(!is.null(memory_limit)) {
    DBI::dbExecute(con, sprintf("SET memory_limit='%s';", memory_limit))
  }
  on.exit(duckdb::dbDisconnect(con, shutdown = TRUE), add = TRUE)

  process_batch <- function(files) {
    ### files <- batches[[3]]
    file_list_sql <- paste0("[", paste0("'", files, "'", collapse = ", "), "]")

    if(apply_thresh) {
      ### do the thresholding (and the "keep row if at least one scenario
      ### cleared its cutoff" filter) inside duckdb instead of R - lets
      ### duckdb's vectorized/columnar engine do this in place rather than
      ### materializing the untransformed data frame in R first.
      ### explicit IS NULL branch matters: SQL's CASE treats an unknown/NULL
      ### condition (`NULL < cutoff`) as non-matching and falls through to
      ### ELSE, silently turning missing raw values into 1. R's
      ### ifelse(NA < cutoff, NA, 1) correctly propagates NA instead.
      scen_exprs <- paste0(
        "CASE WHEN ", scenario, " IS NULL THEN NULL ",
        "WHEN ", scenario, " < cutoff THEN NULL ELSE 1 END AS ", tolower(scenario)
      )
      select_cols <- paste(scen_exprs, collapse = ', ')
      keep_clause <- paste0("(", paste(scenario, ">= cutoff", collapse = ' OR '), ")")
      query_str <- paste0(
        "SELECT \"row\", \"col\", cutoff, ", select_cols, ", ",
        "CAST(regexp_extract(filename, '_SP_([0-9]+)\\.parquet$', 1) AS INTEGER) AS aphia_id ",
        "FROM read_parquet(", file_list_sql, ", filename=true, union_by_name=true) ",
        "WHERE ", keep_clause
      )
    } else {
      select_cols <- paste(scenario, collapse = ', ')
      query_str <- paste0(
        "SELECT \"row\", \"col\", cutoff, ", select_cols, ", ",
        "CAST(regexp_extract(filename, '_SP_([0-9]+)\\.parquet$', 1) AS INTEGER) AS aphia_id ",
        "FROM read_parquet(", file_list_sql, ", filename=true, union_by_name=true)"
      )
    }
    ### optional row and/or col filters; either, both, or neither may be given
    range_clauses <- c(
      if(!is.null(rowrange)) paste0("\"row\" >= ", min(rowrange), " AND \"row\" <= ", max(rowrange)),
      if(!is.null(colrange)) paste0("\"col\" >= ", min(colrange), " AND \"col\" <= ", max(colrange))
    )
    if(length(range_clauses) > 0) {
      query_str <- paste0(
        query_str,
        if(apply_thresh) " AND " else " WHERE ",
        paste(range_clauses, collapse = " AND ")
      )
    }
    DBI::dbGetQuery(con, query_str)
  }

  df_list <- lapply(batches, process_batch)
  df <- collapse::rowbind(df_list) %>%
    janitor::clean_names()

  return(df)
}

### Row/col (as in sdm_by_rc) -> cell-center x/y in degrees on the global 0.05 deg
### grid: row 1 is the northmost row, col 1 the westmost column.
rc_to_xy <- function(df, row_col = 'row', col_col = 'col', res = 0.05, drop = TRUE) {
  row_idx <- df[[row_col]]
  col_idx <- df[[col_col]]
  df <- df |>
    fmutate(x = round(col_idx * res - 180 - res/2, 3),
            y = round(90 - row_idx * res + res/2,  3)) |>
    select(x, y, everything())
  if(drop) df <- df |> select(-all_of(c(row_col, col_col)))
  return(df)
}

### Cell-center x/y in degrees -> row/col.
xy_to_rc <- function(df, x_col = 'x', y_col = 'y', res = 0.05, drop = TRUE) {
  x <- df[[x_col]]
  y <- df[[y_col]]
  df <- df |>
    fmutate(row = as.integer(round((90 - y + res/2) / res)),
            col = as.integer(round((x + 180 + res/2) / res))) |>
    select(row, col, everything())
  if(drop) df <- df |> select(-all_of(c(x_col, y_col)))
  return(df)
}

sample_decomp <- function(df) {
  ### MAJOR REWRITE - full vectorization and use of
  ### collapse::fsum etc within group objects - drop the skew and kurtosis
  ### for speed and ease
  
  # df <- tx_tmp_dfs %>% fsubset(x < -170 & scenario == 'rcp45_2050')
  g <- collapse::GRP(df, ~ cell_id + scenario)
  
  n     <- df$n
  mn    <- df$mean
  var_i <- df$sd^2
  
  ### broadcast pooled n and pooled mean back to row level (for deviations)
  pool_n_bc    <- collapse::fsum(n, g = g, TRA = "replace")
  pool_mean_bc <- collapse::fsum(n * mn, g = g, TRA = "replace") / pool_n_bc
  deviation    <- mn - pool_mean_bc
  
  SS <- (n - 1) * var_i
  SS[n == 1] <- 0
  
  ### group-level pooled n / mean / var / sd
  pool_n    <- collapse::fsum(n, g = g)
  pool_mean <- collapse::fsum(n * mn, g = g) / pool_n
  pool_dev_sum <- collapse::fsum(n * deviation^2, g = g)
  pool_SS   <- collapse::fsum(SS, g = g) + pool_dev_sum
  pool_var  <- pool_SS / (pool_n - 1)
  pool_sd   <- sqrt(pool_var)
  
  summary_df <- data.frame(
    cell_id = g$groups$cell_id,
    n    = pool_n,
    mean = pool_mean,
    sd   = pool_sd,
    row.names = NULL
  )
  
  return(summary_df)
}


plot_map <- function(data, fill_var, lat_color = 'grey30') {
  ### this creates a plot of data, given x, y in a Behrmann projection
  data <- data |>
    filter(!is.na({{ fill_var }}))
  ggplot() +
    geom_raster(data = data, aes(x, y, fill = {{ fill_var }})) +
    map_theme(lat_color = lat_color)
}

map_theme <- function(lat_color = 'grey30') {
  if(!exists('land_sf')) {
    land_sf <- sf::read_sf(here('_data/mregions_2026/world_continents.gpkg')) |> 
      st_transform(crs = '+proj=cea +lat_ts=30 +lon_0=0 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs')
    assign('land_sf', land_sf, envir = .GlobalEnv)
  }
  ### add onto a ggplot map, more flexibility in defining the
  ### raster
  list(
    ### continents:
    geom_sf(data = land_sf,
            fill = 'grey96', color = 'grey50',
            size = .1),
    ### tropics and equator:
    geom_hline(yintercept = c(2907724.470, -2907275.530),
               linetype = 'dashed', linewidth = 0.25, color = lat_color),
    geom_hline(yintercept = 0,
               linetype = 'solid', linewidth = 0.25, color = lat_color),
    ### standardized styling:
    scale_x_continuous(expand = c(0, 0)),
    scale_y_continuous(expand = c(0, 0)),
    theme_void()
  )
}


plot_marginal <- function(df, 
                          var, 
                          data_range = c(-1, 1), 
                          pal = c("#841859", "#FFFFEE", "#005600")) {

  summary_df <- df |>
    ### NOTE: fsummarize doesn't recognize {{ var }} notation
    ### Round to nearest 50km-ish to reduce plotting load
    mutate(y = round(y * 2, -5) / 2) |> 
    group_by(y) |> 
    summarize(m = fmean({{ var }}),
              s = fsd({{ var }}),
              x99 = fquantile({{ var }}, probs = .99),
              x01 = fquantile({{ var }}, probs = .01)) |> 
    arrange(y)
  yrange <- range(df$y)

  ggplot(summary_df) +
    geom_segment(data = data.frame(x = seq(data_range[1], data_range[2], .01)),
                aes(x = x, color = x), linewidth = 1,
                y = yrange[1], yend = yrange[2],
                show.legend = FALSE) +
    scale_color_gradient2(low = pal[1], mid = pal[2], high = pal[3],
                          limits = data_range) +
    geom_path(aes(x = m, y = y)) +
    geom_ribbon(aes(xmin = x01, xmax = x99, y = y), 
                fill = 'grey90', alpha = .20, color = 'white', linewidth = .1) +
    geom_ribbon(aes(xmin = m - s, xmax = m + s, y = y), 
                fill = 'grey20', alpha = .30, color = 'grey60', linewidth = .1) +
    geom_vline(xintercept = 0, color = 'grey30') +
    ### tropics and equator:
    geom_hline(yintercept = c(2907724.470, -2907275.530),
              linetype = 'dashed', linewidth = 0.25, color = 'grey30') +
    geom_hline(yintercept = 0,
              linetype = 'solid', linewidth = 0.25, color = 'grey30') +
    scale_x_continuous(limits = data_range, 
                      breaks = c(min(data_range), 0, max(data_range))) +
    scale_y_continuous(expand = c(0, 0)) +
    theme_minimal() +
    theme(axis.text.y = element_blank(), 
          panel.grid = element_blank(),
          axis.text.x = element_text(family = 'Helvetica'),
          axis.title = element_blank())
}

### Timestamp string in America/Los_Angeles, for log lines and manifests.
.timestamp <- function() {
  format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z", tz = "America/Los_Angeles")
}

### Print a timestamped `...` if `progress` is at least `level` ("terse" < "verbose").
.progress_msg <- function(progress, level, ...) {
  rank <- c(quiet = 0, terse = 1, verbose = 2)
  if (rank[[progress]] >= rank[[level]]) message(.timestamp(), " ", ...)
  invisible()
}

### Stage-level cache check. TRUE when `force` is off, the manifest at `mpath`
### records the same `settings` (compared with all.equal: JSON turns 12 into integer 12L), and every file in `outputs` still exists.
.stage_cached <- function(mpath, settings, outputs, force = FALSE) {
  if (isTRUE(force) || !file.exists(mpath)) return(FALSE)
  old <- tryCatch(jsonlite::read_json(mpath, simplifyVector = TRUE), error = function(e) NULL)
  !is.null(old) && isTRUE(all.equal(old$settings, settings)) && all(file.exists(outputs))
}

### Write the manifest LAST, so an interrupted run is never treated as cached.
.write_stage_manifest <- function(mpath, settings, ...) {
  ensure_parent_dir(mpath)
  jsonlite::write_json(list(settings = settings, ...), mpath,
                       auto_unbox = TRUE, pretty = TRUE, na = "null")
}

### Create the parent directory of `path` if missing (used by the stage manifest).
ensure_parent_dir <- function(path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  invisible(path)
}

### Fingerprint input files (name, size, mtime) for stage-cache settings, so a
### stage reruns when an upstream file is rebuilt. Returns an unnamed character vector.
.file_stamp <- function(paths) {
  if (!all(file.exists(paths))) stop("Missing input file(s): ", paste(paths[!file.exists(paths)], collapse = ", "))
  unname(paste(basename(paths), file.size(paths), as.numeric(file.mtime(paths))))
}
