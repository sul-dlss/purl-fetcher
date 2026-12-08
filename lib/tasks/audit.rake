# frozen_string_literal: true

namespace :audit do
  desc 'Audit all shelved files in the repository'
  task files: :environment do
    started_at = Time.zone.now
    puts "Starting audit of shelved files at #{started_at}..."
    puts "Searching for versions.json files"

    object_count = 0

    # Find all versions.json files in the bucket
    if version_manifests.empty?
      puts "No versions.json files found"
      next
    end

    regex = %r{([^/]*)/versions/versions\.json$}

    version_manifests.each do |version_file_path|
      match_data = regex.match(version_file_path)
      druid = match_data[1]
      object_store = ObjectStore.new(druid:)

      object_count += 1
      expected_files = find_shelved_files_for_all_versions(object_store)

      next if expected_files.empty? # Metadata only object

      found_files = object_store.content_md5s.to_set

      next if expected_files == found_files

      puts "In #{druid}, expected #{expected_files} files but found #{found_files}"
    rescue StandardError => e
      puts "  ERROR: Failed to process #{version_file_path}: #{e.message}"
    end

    finished_at = Time.zone.now
    puts "\n\nAudit complete at #{finished_at}. Scanned #{object_count} objects."
    puts "Elapsed time: #{ActiveSupport::Duration.build((finished_at - started_at).round).inspect}"
  end
end

def version_manifests
  @version_manifests ||= S3ClientFactory.create_client.list_objects_v2(bucket: Settings.s3.bucket).flat_map do |page|
    page.contents.map(&:key).select { it.end_with?('/versions/versions.json') }
  end
end

def find_shelved_files_for_all_versions(object_store)
  VersionedFilesService::VersionsManifest.new(object_store:).versions.flat_map do |version|
    # Parse the cocina.json file
    cocina_data = object_store.read_cocina(version:)

    # Find all shelved files in the cocina data structure
    find_shelved_files_for_version(cocina_data)
  end.to_set
end

def find_shelved_files_for_version(cocina_data)
  shelved_files = []

  # Navigate the cocina structure to find shelved files
  # Structure: structural -> contains (file sets) -> structural -> contains (files)
  file_sets = cocina_data.dig('structural', 'contains')

  return [] unless file_sets.is_a?(Array)

  file_sets.each do |file_set|
    files = file_set.dig('structural', 'contains')
    next unless files.is_a?(Array)

    files.each do |file|
      # Check if this file is marked for shelving
      shelved_files << file['hasMessageDigests'].find { it['type'] == 'md5' }['digest'] if file.dig('administrative', 'shelve') == true
    end
  end

  shelved_files
end
