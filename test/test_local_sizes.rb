# frozen_string_literal: true

require "test_helper"
require "json"
require "static_iiif/jekyll"

class TestLocalSizes < Minitest::Test
  L = StaticIIIF::LocalSizes

  def setup
    @tmp = Dir.mktmpdir
    @src = File.join(@tmp, "site")
    FileUtils.mkdir_p([File.join(@src, "_data"), File.join(@src, "objects/thumbs")])
    FileUtils.cp(File.join(FIXTURES, "site/objects/big_map.jpg"), File.join(@src, "objects/map.jpg"))
    FileUtils.cp(File.join(FIXTURES, "site/objects/Page1.jpg"), File.join(@src, "objects/thumbs/map_th.jpg"))
    File.write(File.join(@src, "_config.yml"), "url: https://example.org\nmetadata: items\n")
    File.write(File.join(@src, "_data/config-metadata.csv"), "field,display_name\ntitle,Title\n")
    File.write(File.join(@src, "_data/items.csv"), <<~CSV)
      objectid,parentid,title,object_location,image_thumb
      one,,One,/objects/map.jpg,/objects/thumbs/map_th.jpg
      set,,Set,,
      set_1,set,Page,objects/map.jpg,
      doc,,PDF,/objects/a.pdf,
      far,,Elsewhere,https://example.com/a.jpg,
    CSV
    @table = File.join(@src, "_data/items.csv")
    @out = File.join(@src, "_iiif/images.csv")
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  def build(name)
    dest = File.join(@tmp, name)
    Jekyll::Site.new(Jekyll.configuration("source" => @src, "destination" => dest, "quiet" => true)).process
    Dir.glob("iiif/3/**/manifest.json", base: dest).sort.to_h { |f| [f, File.read(File.join(dest, f))] }
  end

  def test_paths_from_csv
    assert_equal %w[objects/map.jpg objects/thumbs/map_th.jpg], L.paths_from_csv(@table)
  end

  def test_same_manifests_without_the_images
    L.update(L.paths_from_csv(@table), @out, source: @src)
    with_images = build("with")
    assert_equal %w[iiif/3/one/manifest.json iiif/3/set/manifest.json], with_images.keys

    FileUtils.rm_rf(File.join(@src, "objects"))
    assert_equal with_images, build("without")
  end

  def test_no_manifest_when_the_size_is_unknown
    FileUtils.rm_rf(File.join(@src, "objects"))
    assert_empty build("without")
  end

  def test_the_file_wins_over_the_recorded_size
    L.write(@out, { "objects/map.jpg" => [1, 1] })
    body = JSON.parse(build("with")["iiif/3/one/manifest.json"])["items"][0]
    assert_equal [900, 600], [body["width"], body["height"]]
  end

  def test_update_keeps_sizes_of_absent_images
    paths = L.paths_from_csv(@table)
    assert_equal({ read: 2, kept: 0, missing: [], written: true }, L.update(paths, @out, source: @src))
    assert_equal false, L.update(paths, @out, source: @src)[:written]

    FileUtils.rm(File.join(@src, "objects/map.jpg"))
    result = L.update(paths + ["objects/new.jpg"], @out, source: @src)
    assert_equal({ read: 1, kept: 1, missing: ["objects/new.jpg"], written: false }, result)
    assert_equal [900, 600], L.read(@out)["objects/map.jpg"]
  end

  def test_nothing_is_written_without_local_images
    refute L.update([], @out, source: @src)[:written]
    refute File.exist?(@out)
  end
end
