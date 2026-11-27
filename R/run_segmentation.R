args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% 3:5 || !args[1] %in% c("CONUS", "AK", "HI")) {
  stop(paste("Usage: Rscript R/run_segmentation.R",
             "CONUS|AK|HI EXPOSURE.tif OUTPUT_DIRECTORY",
             "[--prepared] [FINE,MEDIUM[,LARGE]]"),
       call. = FALSE)
}

source("R/exposure_segmentation.R")
counts <- segmentation_counts[[args[1]]]
options <- args[-(1:3)]
count_arg <- options[options != "--prepared"]
if (length(count_arg) > 1L || anyDuplicated(options)) {
  stop("Supply at most one --prepared flag and one comma-separated count list.")
}
if (length(count_arg) == 1L) {
  values <- suppressWarnings(as.numeric(strsplit(count_arg, ",", fixed = TRUE)[[1]]))
  if (length(values) != length(counts) || anyNA(values)) {
    stop("Supply the fine-to-coarse segment counts for ", args[1], ".")
  }
  counts[] <- values
}
result <- generate_firesheds(terra::rast(args[2]), args[1], counts,
                              prepared = "--prepared" %in% options)
write_firesheds(result, args[3])
cat("Wrote", paste(names(result$segments), collapse = ", "), "to", args[3], "\n")
