# Writes SOURCE_SHA256.json (every file except .git/, .validate-work/ and the inventory itself). Run from the archive root.
suppressPackageStartupMessages(library(jsonlite))
files <- sort(list.files(".", recursive = TRUE, all.files = TRUE, no.. = TRUE))
files <- files[!grepl("^(\\.git|\\.validate-work)/", files) & files != "SOURCE_SHA256.json"]
h <- tools::sha256sum(files)
write_json(as.list(setNames(unname(h), files)), "SOURCE_SHA256.json", auto_unbox = TRUE, pretty = TRUE)
cat(length(files), "files hashed\n")
