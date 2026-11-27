# Fireshed Registry community exposure

This example uses simulated fire exposure records to summarize which project
areas contribute to annualized community exposure. It reproduces the regional
community-exposure aggregation from the Fireshed Registry workflow. The project
area polygons come from the Registry's upstream segmentation.

The workflow selects project areas intersecting a state, intersects them with
fire exposure records, and sums annualized housing-unit exposure by project
area and community. For each project area it then reports the number of
communities with positive exposure and the total annualized housing-unit
exposure. A project area that crosses a state boundary retains its full
geometry, consistent with the research script.

## Run the Oregon example

Install `sf` and `dplyr` in R. Install GDAL, GEOS, and PROJ if building `sf`
from source. Use the paths below from the Fireshed Registry project or supply
equivalent inputs as arguments.

```sh
Rscript --vanilla R/summarize_state_exposure.R OR \
  /path/to/registry/shp/input/w11_states.shp \
  /path/to/registry/shp/nested_superpixels/nested_superpixels_10k_ha.shp \
  /path/to/registry/data/cexp_or.Rdata \
  outputs/or_project_area_exposure.gpkg
```

The `project_area_exposure` layer contains project area geometry, the Registry
identifier `id`, `cmfs_cnt` (count of named communities with positive
exposure), and `tot_exp` (total annualized housing-unit exposure). The runner
requires a new output filename for each run.

The Oregon run matched all 1,722 project area IDs and community counts in the
archived combined shapefile. The maximum absolute exposure difference across
areas was (6.6 × 10⁻¹⁴) annualized housing units.

## External inputs

Use the matching versions from the Fireshed Registry research project, or
request them from the project authors. Keep the `.shx`, `.dbf`, and `.prj`
companions with the source shapefiles.

| Input | Required structure |
|---|---|
| Western state boundaries | Polygon layer with two-letter state codes in `postal` and a defined CRS. |
| Registry project areas | Polygon layer with the Registry project-area identifier in `id` and a defined CRS. The archived example uses the 10,000-hectare nested segmentation. |
| State fire exposure workspace | R workspace containing the `cexp` simple-features object with `PerimeterID`, `HUAffectedAnnual`, `GroupName`, and projected geometry. Load an R workspace only from a source you trust. |

## Provenance

The geographic selection, spatial join, and aggregation come from
`R/3_community_crosstab_loop.R` in Cody Evers's Fireshed Registry project.
This release makes the source inputs explicit, runs one state per command, and
writes the combined by-area output to GeoPackage.
