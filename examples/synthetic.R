source("R/exposure_segmentation.R")
set.seed(11)
grid <- terra::rast(nrows = 80, ncols = 80, xmin = 0, xmax = 80000,
                    ymin = 0, ymax = 80000, crs = "EPSG:5070")
xy <- terra::xyFromCell(grid, seq_len(terra::ncell(grid)))
region_mask <- terra::setValues(terra::rast(grid), ifelse(
  (xy[, 1] - 40000)^2 + (xy[, 2] - 40000)^2 < 38000^2, 1, NA
))
points <- data.frame(
  x = c(rnorm(1400, 28000, 4500), rnorm(800, 58000, 2600)),
  y = c(rnorm(1400, 45000, 5200), rnorm(800, 25000, 3900)),
  exposure = rexp(2200)
)
points <- terra::vect(points, geom = c("x", "y"), crs = terra::crs(grid))
exposure <- rasterize_exposure(points, "exposure", grid, region_mask)

counts <- c(project_area = 100L, fireshed = 25L, large_fireshed = 5L)
for (region in names(segmentation_counts)) {
  regional_counts <- counts[names(segmentation_counts[[region]])]
  result <- generate_firesheds(exposure, region, counts = regional_counts)
  labels <- lapply(result$segments, function(x) as.vector(terra::values(x)))
  stopifnot(all(vapply(labels, function(x) identical(is.na(x), is.na(labels[[1]])),
                      logical(1))))
  for (i in seq_len(length(labels) - 1L)) {
    pairs <- unique(data.frame(child = labels[[i]], parent = labels[[i + 1L]]))
    stopifnot(!anyDuplicated(pairs$child))
  }
  destination <- file.path("outputs", paste0("synthetic-", region))
  write_firesheds(result, destination)
  stopifnot(length(sf::st_layers(file.path(destination, "firesheds.gpkg"))$name) ==
              length(regional_counts))
  cat(region, "passed, with", length(unique(stats::na.omit(labels[[1]]))),
      "fine segments\n")
}
