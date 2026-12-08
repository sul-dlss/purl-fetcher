# Syncs the browsable Globus copy of an object's head version.
# This can take a long time for objects with many files, so it runs outside the publish request.
class GlobusSyncJob < ApplicationJob
  def perform(druid)
    VersionedFilesService::Globus.new.sync_druid(druid)
  end
end
