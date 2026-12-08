# frozen_string_literal: true

require 'rails_helper'
require 'rake'

RSpec.describe 'audit:files' do
  subject(:run_task) { Rake::Task['audit:files'].execute }

  let(:druid) { 'druid:bc123df4567' }
  let(:md5) { '3e25960a79dbc69b674cd4ec67a72c62' }
  let(:s3_bucket) { Aws::S3::Bucket.new(Settings.s3.bucket, client: S3ClientFactory.create_client) }
  let(:dro) do
    build(:dro_with_metadata, id: druid).new(
      access: { view: 'world', download: 'world' },
      structural: {
        contains: [
          {
            externalIdentifier: 'bc123df4567_1',
            type: Cocina::Models::FileSetType.file,
            label: 'text file',
            version: 1,
            structural: {
              contains: [
                {
                  externalIdentifier: '1234',
                  type: Cocina::Models::ObjectType.file,
                  label: 'the regular file',
                  filename: 'file2.txt',
                  size: 9,
                  version: 1,
                  hasMessageDigests: [{ type: 'md5', digest: md5 }],
                  administrative: { publish: true, shelve: true }
                }
              ]
            }
          }
        ]
      }
    )
  end

  before(:all) { Rails.application.load_tasks } # rubocop:disable RSpec/BeforeAfterAll

  before do
    write_version(cocina_object: dro)
  end

  after do
    s3_bucket.clear!
  end

  context 'when the shelved files match the content' do
    it 'scans the object' do
      expect { run_task }.to output(/Scanned 1 objects/).to_stdout
    end

    it 'reports no discrepancies' do
      expect { run_task }.not_to output(/expected|ERROR/).to_stdout
    end
  end

  context 'when a shelved file is missing from the content' do
    before do
      ObjectStore.new(druid:).delete_content(md5:)
    end

    it 'reports the discrepancy' do
      expect { run_task }.to output(/In bc123df4567, expected .*#{md5}.* files but found/).to_stdout
    end
  end
end
