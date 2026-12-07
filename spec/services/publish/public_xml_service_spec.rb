# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Publish::PublicXmlService do
  describe '.generate' do
    subject(:ng_xml) { Nokogiri::XML(described_class.generate(public_cocina)) }

    let(:druid) { 'druid:bc123df4567' }
    let(:now) { Time.now.utc }
    let(:mods_ns) { { 'mods' => 'http://www.loc.gov/mods/v3' } }

    before do
      allow(Time).to receive(:now).and_return(now)
      allow(VirtualObject).to receive(:for).and_return([])
    end

    context 'with an item' do
      let(:public_cocina) { build(:dro, id: druid) }

      it 'wraps the MODS in a publicObject' do
        expect(ng_xml.encoding).to eq 'UTF-8'
        expect(ng_xml.root.name).to eq 'publicObject'
        expect(ng_xml.root['id']).to eq druid
        expect(ng_xml.root['published']).to eq now.xmlschema
        expect(ng_xml.root['publishVersion']).to eq "cocina-models/#{Cocina::Models::VERSION}"
        expect(ng_xml.root.element_children.map(&:name)).to eq ['mods']
        expect(ng_xml.at_xpath('/publicObject/mods:mods/mods:titleInfo/mods:title', mods_ns).text).to eq 'factory DRO title'
      end
    end

    context 'with a collection' do
      let(:public_cocina) { build(:collection, id: druid) }

      it 'wraps the MODS in a publicObject' do
        expect(ng_xml.root.element_children.map(&:name)).to eq ['mods']
        expect(ng_xml.at_xpath('/publicObject/mods:mods/mods:titleInfo/mods:title', mods_ns).text).to eq 'factory collection title'
      end
    end

    context 'with constituents' do
      let(:public_cocina) { build(:dro, id: druid) }

      before do
        allow(VirtualObject).to receive(:for).and_return([{ id: 'druid:hj097bm8879', title: 'Constituent' }])
      end

      it 'adds the constituent relations to the MODS' do
        expect(ng_xml.at_xpath('/publicObject/mods:mods/mods:relatedItem[@type="host"]', mods_ns)).to be_present
      end
    end
  end
end
