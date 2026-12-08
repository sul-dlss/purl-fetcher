# frozen_string_literal: true

require 'rails_helper'

RSpec.describe VersionedFilesService::Globus do
  let(:service) { described_class.new }
  let(:druid) { 'bf070wx6289' }
  let(:prefixed_druid) { "druid:#{druid}" }

  let(:globus_pathname) { 'tmp/stacks/globus' }

  let(:object) { VersionedFilesService::Object.new(druid) }
  let(:globus_object_path) { "#{globus_pathname}/bf/070/wx/6289" }
  let(:manifest_path) { Rails.root.join("tmp/globus_manifests/#{druid}.json") }

  let(:cocina_object) do
    build(:dro_with_metadata, id: prefixed_druid).new(access: { view: 'world', download: 'world' }, structural:
        Cocina::Models::DROStructural.new(
          contains: [
            Cocina::Models::FileSet.new(
              externalIdentifier: 'bc123df4567_2',
              type: Cocina::Models::FileSetType.file,
              label: 'text file',
              version: 1,
              structural: Cocina::Models::FileSetStructural.new(
                contains: [
                  Cocina::Models::File.new(
                    externalIdentifier: '1234',
                    type: Cocina::Models::ObjectType.file,
                    label: 'the regular file',
                    filename: 'file2.txt',
                    size: 9, # write_version uses the file name for the file content, so the md5 is of the file name
                    version: 1,
                    hasMessageDigests: [
                      { type: 'md5', digest: '273604bfeef7126abe1f9bff1e45126c' }
                    ],
                    administrative: {
                      publish: true,
                      shelve: true
                    }
                  ),
                  Cocina::Models::File.new(
                    externalIdentifier: '1234',
                    type: Cocina::Models::ObjectType.file,
                    label: 'the hierarchical file',
                    filename: 'files/file2.txt',
                    size: 15, # write_version uses the file name for the file content, so the md5 is of the file name
                    version: 1,
                    hasMessageDigests: [
                      { type: 'md5', digest: '58395b20f9c4531469c7243d30d6c736' }
                    ],
                    administrative: {
                      publish: true,
                      shelve: true
                    }
                  )
                ]
              )
            )
          ]
        ))
  end

  let(:s3_bucket) { Aws::S3::Bucket.new(Settings.s3.bucket, client: s3_client) }
  let(:s3_client) { S3ClientFactory.create_client }

  before do
    FileUtils.rm_rf(globus_pathname)
    FileUtils.rm_f(manifest_path)
    allow(Settings.filesystems).to receive_messages(globus_root: globus_pathname)
  end

  after do
    FileUtils.rm_rf(globus_pathname)
    FileUtils.rm_f(manifest_path)
    s3_bucket.clear!
  end

  describe '#sync_druid' do
    subject(:sync) { service.sync_druid(druid) }

    before do
      write_version(cocina_object:)
      allow(object.object_store).to receive(:read_content).and_call_original
      allow(VersionedFilesService::Object).to receive(:new).with(druid).and_return(object)
    end

    it 'creates copies in the globus directory and records them in the manifest' do
      sync

      expect(File.read("#{globus_object_path}/file2.txt")).to eq 'file2.txt'
      expect(File.read("#{globus_object_path}/files/file2.txt")).to eq 'files/file2.txt'
      expect(Dir.glob("#{globus_object_path}/**/*", File::FNM_DOTMATCH).select { |path| File.file?(path) })
        .to contain_exactly("#{globus_object_path}/file2.txt", "#{globus_object_path}/files/file2.txt")
      expect(JSON.parse(manifest_path.read)).to eq('file2.txt' => '273604bfeef7126abe1f9bff1e45126c',
                                                   'files/file2.txt' => '58395b20f9c4531469c7243d30d6c736')
    end

    context 'when the object has a file named like a temp file for another file' do
      let(:cocina_object) do
        dro = super()
        file_set = dro.structural.contains.first
        regular_file = file_set.structural.contains.first
        temp_named_file = regular_file.new(filename: 'file2.txt.tmp', size: 13,
                                           hasMessageDigests: [{ type: 'md5', digest: '082da768e08f08060204b9c462ffc190' }])
        dro.new(structural: dro.structural.new(contains: [
                                                 file_set.new(structural: file_set.structural.new(contains: [temp_named_file, regular_file]))
                                               ]))
      end

      it 'creates copies of both' do
        sync

        expect(File.read("#{globus_object_path}/file2.txt.tmp")).to eq 'file2.txt.tmp'
        expect(File.read("#{globus_object_path}/file2.txt")).to eq 'file2.txt'
      end
    end

    context 'when the manifest has the right md5 for a file on disk' do
      before do
        FileUtils.mkdir_p(globus_object_path)
        File.write("#{globus_object_path}/file2.txt", 'file2.txt')
        FileUtils.mkdir_p(manifest_path.dirname)
        manifest_path.write({ 'file2.txt' => '273604bfeef7126abe1f9bff1e45126c' }.to_json)
      end

      it 'does not download it again' do
        sync

        expect(object.object_store).not_to have_received(:read_content).with(md5: '273604bfeef7126abe1f9bff1e45126c', response_target: anything)
        expect(object.object_store).to have_received(:read_content).with(md5: '58395b20f9c4531469c7243d30d6c736', response_target: anything)
      end
    end

    context 'when the manifest has a different md5 for a file' do
      before do
        FileUtils.mkdir_p(globus_object_path)
        File.write("#{globus_object_path}/file2.txt", 'stale')
        FileUtils.mkdir_p(manifest_path.dirname)
        manifest_path.write({ 'file2.txt' => 'd41d8cd98f00b204e9800998ecf8427e' }.to_json)
      end

      it 'replaces it' do
        sync

        expect(File.read("#{globus_object_path}/file2.txt")).to eq 'file2.txt'
      end
    end

    context 'when a file is not in the manifest' do
      before do
        FileUtils.mkdir_p(globus_object_path)
        File.write("#{globus_object_path}/file2.txt", 'stale')
      end

      it 'replaces it' do
        sync

        expect(File.read("#{globus_object_path}/file2.txt")).to eq 'file2.txt'
      end
    end

    context 'when a file in the manifest is missing from disk' do
      before do
        FileUtils.mkdir_p(manifest_path.dirname)
        manifest_path.write({ 'file2.txt' => '273604bfeef7126abe1f9bff1e45126c' }.to_json)
      end

      it 'downloads it' do
        sync

        expect(File.read("#{globus_object_path}/file2.txt")).to eq 'file2.txt'
      end
    end

    context 'when the sync is interrupted' do
      before do
        FileUtils.mkdir_p(globus_object_path)
        File.write("#{globus_object_path}/file2.txt", 'file2.txt')
        FileUtils.mkdir_p(manifest_path.dirname)
        manifest_path.write({ 'file2.txt' => '273604bfeef7126abe1f9bff1e45126c', 'files/file2.txt' => 'd41d8cd98f00b204e9800998ecf8427e' }.to_json)
        allow(object.object_store).to receive(:read_content).and_raise(ObjectStore::NotFoundError)
      end

      it 'leaves the manifest vouching only for the files it did not touch' do
        expect { sync }.to raise_error(ObjectStore::NotFoundError)

        expect(JSON.parse(manifest_path.read)).to eq('file2.txt' => '273604bfeef7126abe1f9bff1e45126c')
      end
    end

    context 'when a file is no longer in the head version' do
      before do
        FileUtils.mkdir_p("#{globus_object_path}/old")
        File.write("#{globus_object_path}/old/removed.txt", 'gone')
      end

      it 'removes the file and its empty directory' do
        sync

        expect(File.exist?("#{globus_object_path}/old")).to be false
        expect(File.read("#{globus_object_path}/file2.txt")).to eq 'file2.txt'
      end
    end
  end

  describe '#remove_druid' do
    before do
      FileUtils.mkdir_p("#{globus_object_path}/files")
      File.write("#{globus_object_path}/files/file2.txt", 'files/file2.txt')
      FileUtils.mkdir_p(manifest_path.dirname)
      manifest_path.write({ 'files/file2.txt' => '58395b20f9c4531469c7243d30d6c736' }.to_json)
    end

    it 'removes the globus directory and the manifest for the druid' do
      service.remove_druid(druid)

      expect(File.exist?(globus_object_path)).to be false
      expect(manifest_path).not_to exist
    end
  end
end
