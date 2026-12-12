class S3Store
  class DeleteError < StandardError; end

  # @param prefix [Pathname] The prefix to use for all object paths.
  def initialize(prefix:)
    @prefix = prefix
  end

  # @return [Hash<String, Integer>] the size of each object under path, keyed by path relative to path
  def list_object_sizes(path)
    key_prefix = prefix.join(path).to_s

    s3_client.list_objects_v2(bucket:, prefix: key_prefix).each_page.flat_map(&:contents).to_h do |object|
      [object.key.delete_prefix("#{key_prefix}/"), object.size]
    end
  end

  def get(path, response_target: nil)
    key = prefix.join(path).to_s

    return s3_client.get_object(bucket:, key:, response_target:) if response_target

    resp = s3_client.get_object(bucket:, key:)
    resp.body
  end

  def info(path)
    key = prefix.join(path).to_s

    s3_client.head_object(bucket:, key:)
  end

  # @param source_path [Pathname, String] the local file to upload
  def upload_file(path, source_path)
    key = prefix.join(path).to_s

    Aws::S3::TransferManager.new(client: s3_client).upload_file(source_path, bucket:, key:)
  end

  def put(path, body)
    key = prefix.join(path).to_s

    s3_client.put_object(bucket:, key:, body:)
  end

  def list_objects(path)
    list_object_sizes(path).keys
  end

  def delete(path)
    key = prefix.join(path).to_s

    s3_client.delete_object(bucket:, key:)
  end

  # Delete in batches of 1000, the most S3 allows per request.
  # @raise [DeleteError] if S3 reports that any key could not be deleted
  def delete_objects(paths)
    paths.each_slice(1000) do |batch|
      objects = batch.map { |path| { key: prefix.join(path).to_s } }
      resp = s3_client.delete_objects(bucket:, delete: { objects: })
      next if resp.errors.empty?

      failures = resp.errors.map { |error| "#{error.key} (#{error.code}: #{error.message})" }
      raise DeleteError, "Unable to delete #{failures.join(', ')}"
    end
  end

  private

  attr_accessor :prefix

  def bucket
    Settings.s3.bucket
  end

  def s3_client
    @s3_client ||= S3ClientFactory.create_client
  end
end
