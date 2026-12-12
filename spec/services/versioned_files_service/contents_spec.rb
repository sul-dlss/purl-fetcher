# frozen_string_literal: true

require 'rails_helper'

RSpec.describe VersionedFilesService::Contents do
  let(:service) { described_class.new(object_store:) }
  let(:object_store) { ObjectStore.new(druid:) }
  let(:druid) { 'druid:bc123df4567' }
  let(:md5) { '41446aec93ba8d401a33b46679a7dcaa' }
  let(:source_contents) { 'the quick brown fox' }
  let(:source_path) { Pathname.new('tmp/transfer_contents_spec/source') }
  let(:s3_bucket) { Aws::S3::Bucket.new(Settings.s3.bucket, client: S3ClientFactory.create_client) }

  before do
    FileUtils.rm_rf('tmp/transfer_contents_spec')
    FileUtils.mkdir_p(source_path.dirname)
    File.write(source_path, source_contents)
  end

  after do
    FileUtils.rm_rf('tmp/transfer_contents_spec')
    s3_bucket.clear!
  end

  describe '#move_content' do
    subject(:move) { service.move_content(md5:, source_path:) }

    it 'uploads the source to the content path' do
      move
      expect(read_file("bc/123/df/4567/bc123df4567/content/#{md5}")).to eq(source_contents)
    end

    it 'removes the source file' do
      move
      expect(File.exist?(source_path)).to be false
    end

    context 'when the source is larger than the multipart threshold' do
      let(:source_contents) { 'a' * 6.megabytes }
      let(:s3_client) { S3ClientFactory.create_client }

      before do
        stub_const('Aws::S3::FileUploader::DEFAULT_MULTIPART_THRESHOLD', 5.megabytes)
        allow(S3ClientFactory).to receive(:create_client).and_return(s3_client)
        allow(s3_client).to receive(:create_multipart_upload).and_call_original
      end

      it 'uploads the source in parts' do
        move
        expect(s3_client).to have_received(:create_multipart_upload)
        expect(read_file("bc/123/df/4567/bc123df4567/content/#{md5}")).to eq(source_contents)
      end
    end

    context 'when the content already exists' do
      before do
        write_content(object_store:, md5:, content: 'already here')
        allow(Honeybadger).to receive(:notify)
      end

      it 'does not overwrite the existing content' do
        move
        expect(read_file("bc/123/df/4567/bc123df4567/content/#{md5}")).to eq('already here')
      end

      it 'does not remove the source and notifies Honeybadger' do
        move
        expect(File.exist?(source_path)).to be true
        expect(Honeybadger).to have_received(:notify)
      end
    end

    context 'when the upload fails' do
      before do
        allow(object_store).to receive(:write_content).and_raise(Interrupt)
      end

      it 'leaves the source in place for retry' do
        expect { move }.to raise_error(Interrupt)
        expect(File.exist?(source_path)).to be true
      end
    end
  end
end
