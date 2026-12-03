# frozen_string_literal: true

require "csv"
require "fileutils"
require_relative "image_size"

module StaticIIIF
  # Sizes of the site's own images, kept in one CSV file (default _iiif/images.csv) so that
  # the site can be built where the image files are not, such as a CI job for a repository
  # whose images are too large for git:
  #
  #   path,width,height
  #   objects/map.jpg,6000,4000
  #
  # `static-iiif sizes` writes it where the images are. When an image file is there at build
  # time, its own header is used instead.
  module LocalSizes
    COLUMNS = %w[path width height].freeze
    IMAGE = /\.(?:jpe?g|png)\z/i
    ABSOLUTE = %r{\A[a-z][a-z0-9+.-]*://}i

    module_function

    # { "objects/map.jpg" => [width, height] } (empty if there is no file)
    def read(path)
      return {} unless File.file?(path)

      CSV.foreach(path, headers: true, encoding: "UTF-8").each_with_object({}) do |r, out|
        size = [r["width"].to_i, r["height"].to_i]
        out[key(r["path"])] = size if size.all?(&:positive?)
      end
    end

    # A site path as the file has it: no leading slash.
    def key(path)
      path.to_s.strip.sub(%r{\A/+}, "")
    end

    # The site's own JPEG and PNG paths in columns of metadata CSV files, each once, in order.
    def paths_from_csv(tables, columns: %w[object_location image_thumb])
      Array(tables).flat_map do |table|
        CSV.foreach(table, headers: true, encoding: "UTF-8").flat_map { |r| columns.map { |c| r[c].to_s.strip } }
      end.reject { |p| p.match?(ABSOLUTE) || !p.match?(IMAGE) }.map { |p| key(p) }.uniq
    end

    # Read the size of every image file that is there and write the CSV if anything changed.
    # Images whose file is not there keep the size they had, so new images can be added from
    # a folder that holds only those.
    #
    # Returns { read:, kept:, missing: [paths with no file and no known size], written: }
    def update(paths, out, source: ".")
      table = read(out)
      result = { read: 0, kept: 0, missing: [], written: false }
      paths.each do |path|
        if (size = ImageSize.read(File.join(source, path)))
          table[path] = size
          result[:read] += 1
        elsif table.key?(path)
          result[:kept] += 1
        else
          result[:missing] << path
        end
      end
      result[:written] = write(out, table)
      result
    end

    def write(path, table)
      return false if table.empty? && !File.file?(path)

      content = CSV.generate do |csv|
        csv << COLUMNS
        table.sort.each { |name, size| csv << [name, *size] }
      end
      return false if File.file?(path) && File.read(path, encoding: "UTF-8") == content

      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
      true
    end
  end
end
