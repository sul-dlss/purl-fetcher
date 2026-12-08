# frozen_string_literal: true

# Service for darkening an object.
# This service removes the object's files from S3, and from the globus directory if it is a globus druid.
class DarkenService
  def self.call(...)
    new(...).call
  end

  def initialize(druid)
    @druid_id = DruidTools::Druid.new(druid).id
    @object_store = ObjectStore.new(druid:)
  end

  def call
    @object_store.destroy
    remove_globus_copy
  end

  private

  attr_reader :druid_id

  def remove_globus_copy
    globus_service = VersionedFilesService::Globus.new
    return unless globus_service.globus_druid?(druid_id)

    globus_service.remove_druid(druid_id)
  end
end
