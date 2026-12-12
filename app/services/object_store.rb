class ObjectStore
  class NotFoundError < StandardError; end

  def initialize(druid:)
    @druid = druid
    prefix = DruidTools::Druid.new(druid, nil).pathname
    @storage = S3Store.new(prefix:)
  end

  def read_versions
    get('versions/versions.json')
  rescue Aws::S3::Errors::NoSuchKey
    raise NotFoundError, "No versions found for #{druid}"
  end

  def write_versions(json:)
    put('versions/versions.json', json)
  end

  def write_meta_json(json:)
    put('versions/meta.json', json)
  end

  def read_meta_json
    io = get('versions/meta.json')
    JSON.parse(io.read)
  rescue Aws::S3::Errors::NoSuchKey
    raise NotFoundError, "No versions found for #{druid}"
  end

  def write_cocina(version:, json:)
    put("versions/cocina.#{version}.json", json)
  end

  def read_cocina(version:)
    io = get("versions/cocina.#{version}.json")
    JSON.parse(io.read)
  rescue Aws::S3::Errors::NoSuchKey
    raise NotFoundError, "No cocina found for #{druid}, #{version}"
  end

  def content_exist?(md5:)
    info("content/#{md5}")
    true
  rescue Aws::S3::Errors::NotFound
    false
  end

  # @return [Hash<String, Integer>] the size of each content file, keyed by md5
  def content_sizes
    @storage.list_object_sizes('content')
  end

  def write_public_xml(version:, xml:)
    put("versions/public.#{version}.xml", xml)
  end

  def read_public_xml(version:)
    io = get("versions/public.#{version}.xml")
    io.read
  rescue Aws::S3::Errors::NoSuchKey
    raise NotFoundError, "No public XML found for #{druid}, #{version}"
  end

  # Uses a multipart upload for large files, since a single PUT is limited to 5 GB.
  # @param source_path [Pathname, String] the file to upload
  def write_content(md5:, source_path:)
    upload_file("content/#{md5}", source_path)
  end

  def read_content(md5:, response_target:)
    get("content/#{md5}", response_target:)
  rescue Aws::S3::Errors::NoSuchKey
    raise NotFoundError, "No content found for #{druid}, #{md5}"
  end

  def delete_content(md5:)
    delete("content/#{md5}")
  end

  def content_md5s
    list_objects('content')
  end

  def destroy
    @storage.delete_objects(list_objects(''))
  end

  attr_reader :druid

  delegate :put, :upload_file, :get, :delete, :list_objects, :info, to: :@storage, private: true
end
