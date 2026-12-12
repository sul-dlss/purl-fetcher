class VersionedFilesService
  # Maintains a browsable copy of the head version's files in the /globus directory for the specified druids.
  # Globus needs a browsable filesystem, which the content addressed storage in S3 is not.
  # A manifest per druid (kept outside the globus tree) records the md5 of each file synced,
  # so a sync doesn't have to rehash every existing file to know which ones are current.
  class Globus
    def initialize
      @globus_root = Settings.filesystems.globus_root
      @manifest_root = Rails.root.join(Settings.globus.manifest_root)
      @druid_list = Settings.globus.druid_list
    end

    def sync_all_druids
      @druid_list.each do |druid|
        sync_druid(druid)
      end
    end

    # Make the globus directory for the druid match the head version:
    # files the manifest vouches for are left alone, new or changed files are downloaded from S3,
    # and files that are no longer in the head version are removed.
    # Syncs of the same druid run one at a time; a later sync waits, then syncs to the latest head version.
    def sync_druid(druid)
      with_lock(druid) do
        object = VersionedFilesService::Object.new(druid)
        version = object.version_manifest.head_version
        next unless version

        globus_path = globus_path_for(druid)
        expected = object.file_details_by_md5_for_version(druid, version).to_h { |file| [file.filename, file.md5] }
        synced = read_manifest(druid)
        current = expected.select { |filename, md5| synced[filename] == md5 && (globus_path / filename).file? }

        # Before changing anything, narrow the manifest to the files this sync leaves alone,
        # so an interrupted sync can't leave it vouching for a file that was replaced or removed.
        write_manifest(druid, current)
        remove_unexpected_files(globus_path, expected.keys.map { |filename| globus_path / filename })
        expected.except(*current.keys).each do |filename, md5|
          download(object, md5, globus_path / filename)
        end
        write_manifest(druid, expected)
      end
    end

    # Remove the druid's globus directory, e.g. when the object is darkened.
    def remove_druid(druid)
      with_lock(druid) do
        FileUtils.rm_rf(globus_path_for(druid))
        FileUtils.rm_f(manifest_path_for(druid))
      end
    end

    def globus_path_for(druid)
      DruidTools::PurlDruid.new(druid, @globus_root).pathname
    end

    # @return [Boolean] true if a globus copy is maintained for the druid
    def globus_druid?(druid)
      @druid_list.include?(druid)
    end

    private

    def with_lock(druid)
      lockfile_path = Rails.root.join("tmp/locks/globus-#{druid}.lock")
      FileUtils.mkdir_p(lockfile_path.dirname)
      File.open(lockfile_path, File::RDWR | File::CREAT) do |file|
        file.flock(File::LOCK_EX)
        yield
      end
    end

    def manifest_path_for(druid)
      @manifest_root / "#{druid}.json"
    end

    # @return [Hash<String, String>] filename => md5 of the files known to be in the globus directory
    def read_manifest(druid)
      manifest_path = manifest_path_for(druid)
      manifest_path.exist? ? JSON.parse(manifest_path.read) : {}
    end

    # Write to a temp file and rename it into place, so an interrupted write can't leave a corrupt manifest.
    def write_manifest(druid, files)
      manifest_path = manifest_path_for(druid)
      FileUtils.mkdir_p(manifest_path.dirname)
      temp_path = Pathname("#{manifest_path}.tmp")
      temp_path.write(files.to_json)
      temp_path.rename(manifest_path)
    end

    # Download to a temp file and rename it into place, so Globus users never see a partial file.
    # The random temp name can't collide with another file in the object; it is in the same directory,
    # so the rename is atomic, and a leftover from an interrupted sync is removed by the next sync.
    def download(object, md5, globus_file_path)
      FileUtils.mkdir_p(globus_file_path.dirname)
      temp_path = globus_file_path.dirname / ".#{globus_file_path.basename}.#{SecureRandom.hex(8)}.tmp"
      begin
        object.object_store.read_content(md5:, response_target: temp_path)
        temp_path.rename(globus_file_path)
      ensure
        FileUtils.rm_f(temp_path)
      end
    end

    def remove_unexpected_files(globus_path, expected_paths)
      return unless globus_path.exist?

      (globus_path.glob('**/*', File::FNM_DOTMATCH).select(&:file?) - expected_paths).each(&:delete)
      # Remove directories left empty, deepest first.
      globus_path.glob('**/*/').sort.reverse_each { |dir| dir.rmdir if dir.empty? }
    end
  end
end
