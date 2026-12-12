class VersionedFilesService
  # Support for managing content files.
  class Contents
    # @param object_store [ObjectStore] the object store service
    def initialize(object_store:)
      @object_store = object_store
    end

    # Uploads a content file to the versioned content store and removes the source.
    # S3 uploads (single and multipart) are atomic, so a partially written object is never visible.
    #
    # Idempotent: returns without doing anything if the content already exists.
    #
    # @param md5 [String] the md5 of the source file; also the name of the destination.
    # @param source_path [Pathname, String] the file being moved.
    def move_content(md5:, source_path:)
      if @object_store.content_exist?(md5:)
        Honeybadger.notify("move_content: content already exists for #{@object_store.druid}, #{md5}. You should check that source path has been removed!")
        return
      end

      @object_store.write_content(md5:, source_path:)
      FileUtils.rm(source_path)
    end

    delegate :delete_content, :content_md5s, to: :@object_store
  end
end
