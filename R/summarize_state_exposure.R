# Regional release of the community-exposure calculation in
# R/3_community_crosstab_loop.R from the Fireshed Registry project.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 5L) {
  stop(paste("Usage: Rscript R/summarize_state_exposure.R",
             "STATE STATE_BOUNDARIES.shp PROJECT_AREAS.shp EXPOSURE.Rdata OUTPUT.gpkg"),
       call. = FALSE)
}

library(sf)
library(dplyr)

state <- toupper(args[1])
output <- args[5]
if (file.exists(output)) {
  stop("Choose a new output file: ", output, call. = FALSE)
}

# Preserve the equal-area projection used by the original cross-tabulation.
crs <- paste("+proj=aea +lat_1=29.5 +lat_2=45.5 +lat_0=23 +lon_0=-96",
             "+x_0=0 +y_0=0 +datum=NAD83 +units=m +no_defs")
state_boundary <- st_read(args[2], quiet = TRUE) |>
  filter(postal == state) |>
  st_transform(crs)
if (nrow(state_boundary) == 0L) {
  stop("State boundary not found for ", state, call. = FALSE)
}

areas <- st_read(args[3], quiet = TRUE) |> st_transform(crs)
areas <- areas[lengths(st_intersects(areas, state_boundary)) > 0L, ]

inputs <- new.env()
load(args[4], envir = inputs)
if (!inherits(inputs$cexp, "sf")) {
  stop("The exposure workspace must contain the sf object 'cexp'.", call. = FALSE)
}
exposure <- inputs$cexp |>
  transmute(perimeterid = PerimeterID, huexp = HUAffectedAnnual,
            community = GroupName) |>
  st_transform(crs)

by_community <- st_join(areas, exposure) |>
  st_drop_geometry() |>
  group_by(id, community) |>
  summarize(huexp = sum(huexp), igcnt = n_distinct(perimeterid), .groups = "drop")

by_area <- areas |>
  left_join(by_community, by = "id") |>
  filter(!is.na(community), community != "No_Community_0000") |>
  group_by(id) |>
  summarize(cmfs_cnt = sum(huexp > 0, na.rm = TRUE),
            tot_exp = sum(huexp, na.rm = TRUE), .groups = "drop")

dir.create(dirname(output), recursive = TRUE, showWarnings = FALSE)
st_write(by_area, output, layer = "project_area_exposure", quiet = TRUE)
cat(sprintf("Wrote %d project areas to %s\n", nrow(by_area), output))
