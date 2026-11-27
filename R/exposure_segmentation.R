# Regional settings from 2_image_seg.R and hawaii_firesheds_final.qmd.
segmentation_counts <- list(
  CONUS = c(project_area = 201600L, fireshed = 20160L, large_fireshed = 4050L),
  AK = c(project_area = 61760L, fireshed = 6175L, large_fireshed = 1235L),
  HI = c(project_area = 2000L, fireshed = 190L)
)

# Sum the modeled exposure attached to each ignition point within its grid cell.
rasterize_exposure <- function(points, field, template, mask) {
  exposure <- terra::values(points)[[field]]
  if (!is.numeric(exposure) || any(!is.finite(exposure) | exposure < 0)) {
    stop("The point exposure field must contain finite, nonnegative numbers.")
  }
  projected <- terra::project(points, terra::crs(template))
  surface <- terra::rasterize(projected, template, field = field, fun = "sum",
                              background = 0)
  terra::mask(surface, mask)
}

prepare_exposure <- function(exposure, region, radius_m = 10000) {
  limits <- terra::global(exposure, c("min", "max"), na.rm = TRUE)
  if (!is.finite(limits$min) || !is.finite(limits$max) ||
      limits$min < 0 || limits$max <= 0) {
    stop("The exposure raster must contain nonnegative land values and positive exposure.")
  }
  if (region == "HI") {
    # The final Hawaii notebook uses a fourth-root transform.
    return(terra::stretch(sqrt(sqrt(exposure)), minv = 0, maxv = 100,
                          minq = 0, maxq = 1))
  }

  positive <- terra::ifel(exposure > 0, exposure, NA)
  floor_value <- terra::global(positive, "min", na.rm = TRUE)[[1]] / 10
  logged <- log10(terra::ifel(exposure == 0, floor_value, exposure))
  weights <- terra::focalMat(logged, d = radius_m, type = "circle")
  weights <- ifelse(weights > 0, 1, NA_real_)
  smoothed <- terra::focal(logged, w = weights, fun = "mean", na.rm = TRUE)
  terra::mask(smoothed, exposure)
}

segment_slico <- function(surface, count) {
  intensity <- terra::as.matrix(surface, wide = TRUE)
  # This low-valued border follows the continental Registry workflow.
  intensity[is.na(intensity)] <- min(intensity, na.rm = TRUE) - 0.0001
  limits <- range(intensity)
  if (diff(limits) == 0) stop("SLICO requires a surface with varying values.")
  intensity <- 255 * (intensity - limits[1]) / diff(limits)
  rgb <- array(rep(intensity, 3), dim = c(dim(intensity), 3))
  labels <- OpenImageR::superpixels(
    input_image = rgb, method = "slico", superpixel = count,
    compactness = 1, return_labels = TRUE, verbose = FALSE
  )$labels
  if (!identical(dim(labels), dim(intensity))) {
    stop("SLICO label dimensions do not match the input grid.")
  }
  terra::mask(terra::setValues(terra::rast(surface), as.vector(t(labels))), surface)
}

nest_labels <- function(child, parent) {
  cells <- data.table::data.table(
    child = as.vector(terra::values(child)),
    parent = as.vector(terra::values(parent))
  )
  overlaps <- cells[!is.na(child) & !is.na(parent), .N, by = .(child, parent)]
  # Assign each child by greatest shared cell count. A smaller ID breaks ties.
  data.table::setorder(overlaps, child, -N, parent)
  crosswalk <- unique(overlaps, by = "child")
  new_parent <- terra::subst(child, crosswalk$child, crosswalk$parent, others = NA)
  list(raster = new_parent, crosswalk = as.data.frame(crosswalk))
}

generate_firesheds <- function(exposure, region, counts = segmentation_counts[[region]],
                               prepared = FALSE, radius_m = 10000) {
  if (!region %in% names(segmentation_counts)) stop("Use CONUS, AK, or HI.")
  if (terra::nlyr(exposure) != 1L || isTRUE(terra::is.lonlat(exposure)) ||
      !isTRUE(sf::st_crs(exposure)$units_gdal %in% c("metre", "meter"))) {
    stop("Supply a single-band exposure raster in a projected CRS using metres.")
  }
  if (!identical(names(counts), names(segmentation_counts[[region]])) ||
      any(!is.finite(counts) | counts < 2L | counts != trunc(counts) |
          counts >= terra::ncell(exposure))) {
    stop("Supply an integer segment count between 2 and ncell - 1 for every scale.")
  }
  surface <- if (prepared) exposure else prepare_exposure(exposure, region, radius_m)
  raw <- lapply(counts, function(count) {
    if (region == "HI") {
      polygons <- supercells::supercells(surface, k = count, compactness = 50)
      terra::rasterize(terra::vect(polygons), surface, field = "supercells") |>
        terra::mask(surface)
    } else {
      segment_slico(surface, count)
    }
  })

  project_to_fireshed <- nest_labels(raw$project_area, raw$fireshed)
  segments <- list(project_area = raw$project_area, fireshed = project_to_fireshed$raster)
  links <- list(project_to_fireshed = project_to_fireshed$crosswalk)
  if ("large_fireshed" %in% names(raw)) {
    fireshed_to_large <- nest_labels(raw$fireshed, raw$large_fireshed)
    segments$large_fireshed <- terra::subst(
      segments$fireshed, fireshed_to_large$crosswalk$child,
      fireshed_to_large$crosswalk$parent, others = NA
    )
    links$fireshed_to_large <- fireshed_to_large$crosswalk
  }

  list(segments = segments, crosswalks = links)
}

write_firesheds <- function(result, output_dir) {
  if (dir.exists(output_dir)) stop("Choose a new output directory.")
  dir.create(output_dir, recursive = TRUE)
  gpkg <- file.path(output_dir, "firesheds.gpkg")
  for (name in names(result$segments)) {
    labels <- result$segments[[name]]
    names(labels) <- "segment_id"
    terra::writeRaster(labels, file.path(output_dir, paste0(name, ".tif")),
                       datatype = "INT4S")
    polygons <- sf::st_as_sf(terra::as.polygons(labels))
    polygons$area_ha <- as.numeric(sf::st_area(polygons)) / 10000
    sf::st_write(polygons, gpkg, layer = name, quiet = TRUE)
  }
  for (name in names(result$crosswalks)) {
    utils::write.csv(result$crosswalks[[name]], file.path(output_dir, paste0(name, ".csv")),
                     row.names = FALSE)
  }
  invisible(gpkg)
}
