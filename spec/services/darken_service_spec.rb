# frozen_string_literal: true

require 'rails_helper'

RSpec.describe DarkenService do
  subject(:darken) { described_class.call("druid:#{druid}") }

  let(:object_store) { ObjectStore.new(druid:) }
  let(:globus_pathname) { 'tmp/stacks/globus' }
  let(:globus_object_path) { VersionedFilesService::Globus.new.globus_path_for(druid) }

  before do
    allow(Settings.filesystems).to receive_messages(globus_root: globus_pathname)
    object_store.write_versions(json: { versions: { '1': { date: '2024' } }, head: "1" }.to_json)
    FileUtils.mkdir_p(globus_object_path)
    File.write(globus_object_path / 'file2.txt', 'file2.txt')
  end

  after do
    FileUtils.rm_rf(globus_pathname)
  end

  context 'with a globus druid' do
    let(:druid) { 'bf070wx6289' }

    it 'removes the object from S3 and the globus directory' do
      darken

      expect { object_store.read_versions }.to raise_error(ObjectStore::NotFoundError)
      expect(globus_object_path).not_to exist
    end
  end

  context 'with a druid that is not a globus druid' do
    let(:druid) { 'bc123df4567' }

    it 'removes the object from S3 and leaves the globus directory alone' do
      darken

      expect { object_store.read_versions }.to raise_error(ObjectStore::NotFoundError)
      expect(globus_object_path).to exist
    end
  end
end
