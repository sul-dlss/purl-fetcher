class CocinaObjectStore
  def self.find(druid)
    object_store = ObjectStore.new(druid:)
    version = VersionedFilesService::VersionsManifest.new(object_store:).head_version
    object_store.read_cocina(version:)
  end
end
