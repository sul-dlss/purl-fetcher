# frozen_string_literal: true

require 'rails_helper'

RSpec.describe S3Store do
  subject(:store) { described_class.new(prefix: Pathname.new('bc/123/df/4567/bc123df4567')) }

  let(:s3_client) { Aws::S3::Client.new(stub_responses: true) }

  before do
    allow(S3ClientFactory).to receive(:create_client).and_return(s3_client)
  end

  describe '#list_objects' do
    before do
      s3_client.stub_responses(:list_objects_v2, [
                                 { contents: [{ key: 'bc/123/df/4567/bc123df4567/content/1.txt' }],
                                   is_truncated: true, next_continuation_token: 'page2' },
                                 { contents: [{ key: 'bc/123/df/4567/bc123df4567/content/2.txt' }],
                                   is_truncated: false }
                               ])
    end

    it 'returns keys from every page, relative to the path' do
      expect(store.list_objects('content')).to eq ['1.txt', '2.txt']
      expect(s3_client.api_requests.map { it[:params][:continuation_token] }).to eq [nil, 'page2']
    end
  end

  describe '#delete_objects' do
    let(:paths) { Array.new(1001) { |i| "content/#{i}" } }

    it 'deletes the objects in batches of 1000' do
      store.delete_objects(paths)

      batches = s3_client.api_requests.map { it[:params][:delete][:objects] }
      expect(batches.map(&:size)).to eq [1000, 1]
      expect(batches.first.first).to eq(key: 'bc/123/df/4567/bc123df4567/content/0')
    end

    context 'when S3 fails to delete some keys' do
      before do
        s3_client.stub_responses(:delete_objects, errors: [{ key: 'bc/123/df/4567/bc123df4567/content/3',
                                                             code: 'AccessDenied', message: 'Access Denied' }])
      end

      it 'raises an error listing the failed keys' do
        expect { store.delete_objects(paths) }.to raise_error(
          S3Store::DeleteError,
          'Unable to delete bc/123/df/4567/bc123df4567/content/3 (AccessDenied: Access Denied)'
        )
      end
    end
  end
end
