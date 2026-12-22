make_temp_pkg <- function(desc_lines) {
  dir <- tempfile("htmlwidgets-scaffold-")
  dir.create(file.path(dir, "R"), recursive = TRUE)
  writeLines(desc_lines, file.path(dir, "DESCRIPTION"))
  dir
}

read_dep_pkgs <- function(desc_path, field) {
  dcf <- read.dcf(desc_path)
  if (!field %in% colnames(dcf)) {
    return(character())
  }
  val <- dcf[[1, field]]
  if (is.na(val) || !nzchar(trimws(val))) {
    return(character())
  }
  trimws(sub("\\s*\\(.*", "", unlist(strsplit(val, ","))))
}

test_that("scaffoldWidget adds htmlwidgets to Imports in DESCRIPTION", {
  dir <- make_temp_pkg(c(
    "Package: testpkg",
    "Title: Test Package",
    "Version: 0.0.0.9000"
  ))
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)

  old_wd <- setwd(dir)
  on.exit(setwd(old_wd), add = TRUE)

  suppressMessages(scaffoldWidget("mywidget", edit = FALSE))

  expect_true("htmlwidgets" %in% read_dep_pkgs("DESCRIPTION", "Imports"))
  expect_true(file.exists("R/mywidget.R"))
  expect_true(file.exists("inst/htmlwidgets/mywidget.yaml"))
  expect_true(file.exists("inst/htmlwidgets/mywidget.js"))
})

test_that("scaffoldWidget preserves existing Imports and avoids duplicates", {
  cases <- list(
    list(
      desc = c("Package: p1", "Imports: jsonlite"),
      expect_imports = c("jsonlite", "htmlwidgets"),
      unchanged = FALSE
    ),
    list(
      desc = c("Package: p2", "Imports:", "    htmltools (>= 0.5.0),", "    jsonlite"),
      expect_imports = c("htmltools", "jsonlite", "htmlwidgets"),
      unchanged = FALSE
    ),
    list(
      desc = c("Package: p3", "Imports: myhtmlwidgets"),
      expect_imports = c("myhtmlwidgets", "htmlwidgets"),
      unchanged = FALSE
    ),
    list(
      desc = c("Package: p4", "Imports: htmlwidgets (>= 1.5.0)"),
      expect_imports = "htmlwidgets",
      unchanged = TRUE
    ),
    list(
      desc = c("Package: p5", "Depends: htmlwidgets"),
      expect_imports = character(),
      unchanged = TRUE
    )
  )

  for (case in cases) {
    dir <- make_temp_pkg(case$desc)
    local({
      old_wd <- setwd(dir)
      on.exit(setwd(old_wd), add = TRUE)
      suppressMessages(scaffoldWidget("w", edit = FALSE))
    })

    if (case$unchanged) {
      expect_identical(readLines(file.path(dir, "DESCRIPTION")), case$desc)
    } else {
      expect_setequal(
        read_dep_pkgs(file.path(dir, "DESCRIPTION"), "Imports"),
        case$expect_imports
      )
    }
    unlink(dir, recursive = TRUE)
  }
})

test_that("scaffoldWidget generates valid roxygen docs for widget constructor", {
  dir <- make_temp_pkg(c(
    "Package: testpkg",
    "Title: Test Package",
    "Version: 0.0.0.9000"
  ))
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)

  old_wd <- setwd(dir)
  on.exit(setwd(old_wd), add = TRUE)

  suppressMessages(scaffoldWidget("mywidget", edit = FALSE))

  lines <- readLines("R/mywidget.R")
  roxy_lines <- grep("^#'", lines, value = TRUE)
  expect_false(any(grepl("<[^>]+>", roxy_lines)))

  if (requireNamespace("commonmark", quietly = TRUE)) {
    roxy_text <- paste(sub("^#' ?", "", roxy_lines), collapse = "\n")
    xml <- commonmark::markdown_xml(roxy_text)
    expect_false(grepl("<html_block", xml, fixed = TRUE))
  }

  env <- new.env(parent = baseenv())
  sys.source("R/mywidget.R", envir = env)

  fn_line <- grep("^mywidget <- function", lines)[1]
  block_lines <- lines[seq_len(fn_line - 1)]
  param_lines <- grep("^#' @param ", block_lines, value = TRUE)
  documented_params <- unlist(strsplit(
    sub("^#' @param ([^ ]+) .*", "\\1", param_lines),
    ","
  ))
  expect_true(all(names(formals(env$mywidget)) %in% documented_params))
})
