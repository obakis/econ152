# Install every R package of the course that is not installed yet.
# The list is in mypackages.txt (same folder).
# Run in a terminal:   Rscript install_packages.R
# or in R / RStudio / Positron:   source("install_packages.R")

lines <- readLines("mypackages.txt", warn = FALSE)
lines <- trimws(sub("#.*", "", lines))
pkgs <- lines[lines != ""]

missing <- setdiff(pkgs, rownames(installed.packages()))
if (length(missing) > 0) {
  install.packages(missing, repos = "https://cloud.r-project.org")
}

ok <- pkgs %in% rownames(installed.packages())
cat(sprintf("%-14s %s\n", pkgs, ifelse(ok, "installed", "MISSING")), sep = "")
if (!all(ok)) cat("\nSome packages could not be installed: see the messages above.\n")