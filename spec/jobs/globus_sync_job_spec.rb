# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GlobusSyncJob do
  let(:globus) { instance_double(VersionedFilesService::Globus, sync_druid: nil) }

  before do
    allow(VersionedFilesService::Globus).to receive(:new).and_return(globus)
  end

  it 'syncs the druid' do
    described_class.perform_now('bf070wx6289')

    expect(globus).to have_received(:sync_druid).with('bf070wx6289')
  end
end
