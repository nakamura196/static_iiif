# frozen_string_literal: true

require "test_helper"
require "fileutils"
require "open3"
require "rbconfig"
require "yaml"
require "static_iiif/jekyll"

# script/vendor_jekyll.rb copies the library into a site's _plugins/. The copy
# must write the same site as the gem, with no gem loaded.
class TestVendorJekyll < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  SCRIPT = File.join(ROOT, "script/vendor_jekyll.rb")

  def vendor(site, *args)
    Open3.capture2e(RbConfig.ruby, SCRIPT, site, *args)
  end

  def with_site
    Dir.mktmpdir do |dir|
      site = File.join(dir, "site")
      FileUtils.mkdir_p(File.join(site, "_data"))
      FileUtils.mkdir_p(File.join(site, "objects"))
      %w[map p1 p2].each { |n| FileUtils.cp(File.join(FIXTURES, "site/objects/Page1.jpg"), File.join(site, "objects/#{n}.jpg")) }
      File.write(File.join(site, "_data/metadata.csv"), <<~CSV)
        objectid,parentid,title,description,rightsstatement,object_location
        map,,Map,A campus map,https://creativecommons.org/licenses/by/4.0/,/objects/map.jpg
        book,,Book,,,
        book_1,book,Book p. 1,,,/objects/p1.jpg
        book_2,book,Book p. 2,,,/objects/p2.jpg
      CSV
      File.write(File.join(site, "_data/config-metadata.csv"), "field,display_name\ntitle,Title\n")
      File.write(File.join(site, "_config.yml"),
                 { "url" => "https://example.org", "baseurl" => "/demo", "title" => "Demo", "metadata" => "metadata" }.to_yaml)
      yield site, dir
    end
  end

  def test_copy_keeps_lib_and_the_command_side_by_side
    with_site do |site|
      _, status = vendor(site)
      assert status.success?
      plugin = File.join(site, "_plugins/static_iiif")
      assert File.exist?(File.join(plugin, "lib/static_iiif.rb"))
      assert File.exist?(File.join(plugin, "lib/static_iiif/jekyll.rb"))
      assert File.exist?(File.join(plugin, "LICENSE"))
      assert File.executable?(File.join(plugin, "exe/static-iiif"))
      out, status = Open3.capture2e({ "RUBYOPT" => nil }, RbConfig.ruby, File.join(plugin, "exe/static-iiif"), "--version")
      assert status.success?, out
      # (under `bundle exec`, Bundler has loaded this checkout's version.rb too: a warning comes first)
      assert_equal StaticIIIF::VERSION, out.lines.last.strip
    end
  end

  def test_copied_library_builds_the_same_site_without_the_gem
    with_site do |site, dir|
      vendor(site)
      # In-process build with the gem (lib/ of this checkout). Jekyll also loads
      # the copy here, so build the gem's site from a folder without it.
      gem_site = File.join(dir, "gem-site")
      FileUtils.cp_r(site, gem_site)
      FileUtils.rm_rf(File.join(gem_site, "_plugins"))
      gem_dest = File.join(dir, "gem")
      ::Jekyll::Site.new(::Jekyll.configuration("source" => gem_site, "destination" => gem_dest, "quiet" => true)).process
      # A separate Ruby with Jekyll but without requiring static_iiif: the manifests
      # can only come from _plugins/. (Bundler reads this checkout's gemspec, which
      # loads version.rb and nothing else.)
      vendored_dest = File.join(dir, "vendored")
      build = 'Jekyll::Site.new(Jekyll.configuration("source" => ARGV[0], "destination" => ARGV[1], ' \
              '"quiet" => true)).process; gem = $LOADED_FEATURES.grep(%r{/lib/static_iiif(?!/version)}) ' \
              '.reject { |f| f.include?("/_plugins/") }; abort gem.inspect unless gem.empty?'
      out, status = Open3.capture2e({ "RUBYOPT" => nil }, RbConfig.ruby, "-rjekyll", "-e", build, site, vendored_dest)
      assert status.success?, out
      %w[iiif/3/map/manifest.json iiif/3/book/manifest.json].each do |name|
        assert_equal File.read(File.join(gem_dest, name)), File.read(File.join(vendored_dest, name)), name
      end
      refute File.exist?(File.join(vendored_dest, "_plugins")), "the copy must not be published"
    end
  end

  def test_check
    with_site do |site|
      _, status = vendor(site, "--check")
      refute status.success?
      vendor(site)
      _, status = vendor(site, "--check")
      assert status.success?
      File.write(File.join(site, "_plugins/static_iiif/lib/static_iiif/manifest.rb"), "# edited\n", mode: "a")
      out, status = vendor(site, "--check")
      refute status.success?
      assert_match "lib/static_iiif/manifest.rb", out
    end
  end
end
