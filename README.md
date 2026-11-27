# Fireshed generator

Turn modeled wildfire exposure from ignition locations into nested planning
areas for the contiguous United States (CONUS), Alaska, and Hawaii. The workflow
sums exposure by grid cell, transforms the exposure surface, and segments it
into superpixels. It nests fine project areas inside coarser firesheds by
assigning each fine segment to the coarse segment with which it shares the most
cells.

| Region | Exposure surface and segmentation | Approximate planning-area targets |
|---|---|---|
| CONUS | Log-transformed annual exposure, smoothed over a 10 km neighborhood, then segmented with OpenImageR SLICO. | 10,000 ha project areas, 100,000 ha firesheds, and 500,000 ha larger firesheds |
| Alaska | The same SLICO approach on an Alaska grid with regional segment counts. | 10,000 ha, 100,000 ha, and 500,000 ha |
| Hawaii | Fourth-root transformation of expected housing-unit exposure, then `supercells` segmentation. | 10,000 ha project areas and 100,000 ha firesheds |

The historical segment counts are requests to the algorithms. Masking to land
and nesting can change the number and shape of the resulting planning areas.

## Run the example

Install the R dependencies and run from the repository root.

```r
install.packages(c("terra", "sf", "data.table", "OpenImageR", "supercells"))
```

```sh
Rscript --vanilla examples/synthetic.R
```

The example creates fictional ignition points and a land mask, sums exposure
into a raster, then runs all three regional configurations with smaller
segment counts. The example checks that each fine segment belongs to one
parent and that the GeoPackage contains the expected layers.

## Run on an exposure grid

```sh
Rscript --vanilla R/run_segmentation.R CONUS /path/to/exposure.tif outputs/conus
Rscript --vanilla R/run_segmentation.R AK /path/to/exposure.tif outputs/alaska
Rscript --vanilla R/run_segmentation.R HI /path/to/exposure.tif outputs/hawaii
```

Use a single-band exposure GeoTIFF with a projected CRS in metres. Supply
nonnegative exposure per cell, zero for land cells with no exposure, and
`NA` outside the land and analysis mask. For Hawaii, use the intended island
footprint and fill interior gaps before segmentation. For example, the
original Hawaii workflow assigned the smallest positive exposure to missing
cells inside its prepared footprint. The regional scripts use different
grids and regional masks. Ask the project authors for the prepared versions
matching the release of interest.

To start with modeled ignitions, use `rasterize_exposure()` in
`R/exposure_segmentation.R`. It expects a projected single-band template,
a land mask, and a point layer with a numeric exposure field such as
`HUAffectedAnnual`. The point layer may use a different CRS if it is defined.

```r
source("R/exposure_segmentation.R")
grid <- terra::rast("template.tif")
mask <- terra::rast("land-mask.tif")
points <- terra::vect("ignitions.gpkg")
exposure <- rasterize_exposure(points, "HUAffectedAnnual", grid, mask)
terra::writeRaster(exposure, "exposure.tif")
```

Use `--prepared` if the input is already the transformed and masked
segmentation surface. For a small region, append a comma-separated list of
segment counts in fine-to-coarse order. CONUS and Alaska take three counts.
Hawaii takes two. Choose a fresh output directory on each run.

Each run writes GeoTIFF label grids, a GeoPackage with a polygon layer for each
scale and area in hectares, and CSV crosswalks with shared-cell counts. Full
regional runs can require substantial memory because segmentation works on the
regional image. Large research rasters, land masks, point records, and archived
outputs are external inputs.

The release was verified with the synthetic point example and an 80-by-80-cell
window from each regional exposure raster. Full regional runs and equivalence
to the archived boundaries have yet to be verified.

## Research provenance

The CONUS and Alaska implementation follows Cody Evers's Fireshed Registry
scripts `R/0_prep_igpts_w11.R`, `R/1_image_seg_prep.R`, and
`R/2_image_seg.R` with the SLICO helper from `R/2_image_seg_func.R`.
The Hawaii implementation follows the final `hawaii_firesheds_final.qmd`
notebook. This release uses an explicit raster mask and generates nested
polygons from raster labels. The historical workflow included regional
calibration and, in Hawaii, manual QGIS adjustments after segmentation.

[Community exposure aggregation](COMMUNITY_EXPOSURE.md) is a downstream
example that summarizes exposure within existing project areas.
