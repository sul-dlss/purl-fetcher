# frozen_string_literal: true

require 'rails_helper'

RSpec.describe VersionedFilesService::Metadata do
  describe '.deep_compact_blank' do
    subject { described_class.deep_compact_blank(input) }

    context 'with false values' do
      let(:input) do
        {
          administrative: {
            publish: true,
            sdrPreserve: false,
            shelve: true
          }
        }
      end

      it { is_expected.to eq(input) }
    end
  end

  describe '#write_cocina' do
    let(:druid) { 'druid:bc123df4567' }
    let(:metadata) { described_class.new(object_store: ObjectStore.new(druid:)) }
    let(:cocina) { build(:dro_with_metadata, id: druid).new(access: { view: 'world', download: 'world' }) }

    after do
      Aws::S3::Bucket.new(Settings.s3.bucket, client: S3ClientFactory.create_client).clear!
    end

    it 'merges the given label into the written cocina json' do
      metadata.write_cocina(version: 1, cocina:, label: 'Computed label')

      written = JSON.parse(read_file('bc/123/df/4567/bc123df4567/versions/cocina.1.json'))
      expect(written['label']).to eq 'Computed label'
    end
  end
end
