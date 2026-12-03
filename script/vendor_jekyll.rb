#!/usr/bin/env ruby
# frozen_string_literal: true

# Copies the library into a site's _plugins/ folder, so the site can use
# static_iiif without adding the gem to its Gemfile (for CollectionBuilder
# add-ons and templates, whose users copy files rather than edit a Gemfile).
#
#   ruby script/vendor_jekyll.rb SITE_DIR            # write SITE_DIR/_plugins/static_iiif/
#   ruby script/vendor_jekyll.rb SITE_DIR --check    # exit 1 if the copy differs from this checkout
#
# The gem stays the source of truth: do not edit the copy, run this again.
#
# Jekyll requires every .rb file under _plugins/, so the copy holds lib/ as it
# is: lib/static_iiif.rb loads the rest, and lib/static_iiif/jekyll.rb is the
# plugin. That includes the Rake task, which requires rake; CollectionBuilder
# sites have rake in their Gemfile, and the site's rakelib/ loads the task from
# here. The command-line tool goes to exe/ (no .rb, so Jekyll leaves it alone),
# next to lib/ as in the gem: `ruby _plugins/static_iiif/exe/static-iiif sizes`.

require "fileutils"

ROOT = File.expand_path("..", __dir__)
require File.join(ROOT, "lib/static_iiif/version")

FILES = (Dir.glob("lib/**/*.rb", base: ROOT) + %w[exe/static-iiif LICENSE]).sort.freeze

README = <<~MD
  # static_iiif #{StaticIIIF::VERSION} (copied library)

  This folder is a copy of the [static_iiif](https://github.com/nakamura196/static_iiif)
  gem, version #{StaticIIIF::VERSION}. Jekyll loads it from `_plugins/`, so the site does
  not need the gem in its `Gemfile`. The Rake task (`lib/static_iiif/rake_task.rb`) and the
  command-line tool (`ruby _plugins/static_iiif/exe/static-iiif`) work from here too.

  Do not edit these files. Send fixes to static_iiif (issue or pull request), then update
  the copy with `ruby script/vendor_jekyll.rb <site>` in a checkout of static_iiif
  (`--check` tells whether the copy matches). If the `Gemfile` also lists the `static_iiif`
  gem, remove one of the two: Jekyll would load both.

  License: MIT (see `LICENSE`).
MD

def expected
  FILES.to_h { |f| [f, File.binread(File.join(ROOT, f))] }.merge("README.md" => README)
end

def actual(dest)
  Dir.glob("**/*", base: dest).reject { |f| File.directory?(File.join(dest, f)) }
     .to_h { |f| [f, File.binread(File.join(dest, f))] }
end

site, flag = ARGV
abort "usage: ruby script/vendor_jekyll.rb SITE_DIR [--check]" if site.nil? || (flag && flag != "--check")
abort "static_iiif: #{site} is not a folder" unless File.directory?(site)

dest = File.join(site, "_plugins", "static_iiif")
want = expected

if flag == "--check"
  have = File.directory?(dest) ? actual(dest) : {}
  diff = (want.keys | have.keys).sort.reject { |f| want[f] == have[f] }
  if diff.empty?
    puts "static_iiif: #{dest} matches #{StaticIIIF::VERSION}"
  else
    warn "static_iiif: #{dest} differs from #{StaticIIIF::VERSION}: #{diff.join(', ')}"
    exit 1
  end
else
  FileUtils.rm_rf(dest)
  want.each do |f, content|
    path = File.join(dest, f)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, content)
  end
  FileUtils.chmod(0o755, File.join(dest, "exe/static-iiif"))
  puts "static_iiif: wrote #{want.length} files to #{dest} (#{StaticIIIF::VERSION})"
end
