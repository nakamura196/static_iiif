# Notes for Claude Code

- This gem is the source of truth for the copies in `_plugins/static_iiif/` of
  static-iiif_cb-add-on and cb-multilingual (see "Copies in other repositories" in README.md).
  Fix bugs here, never in a copy; after a release, update each copy with
  `ruby script/vendor_jekyll.rb <site>` and check it with `--check`.
