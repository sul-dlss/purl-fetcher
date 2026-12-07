# frozen_string_literal: true

module Publish
  # Exports the public XML (a MODS record in a publicObject wrapper) that we display on purl.stanford.edu
  class PublicXmlService
    def self.generate(public_cocina)
      new(public_cocina:).to_xml
    end

    # @param [Cocina::Models::DRO, Cocina::Models::Collection] public_cocina a cocina object stripped of non-public data
    def initialize(public_cocina:)
      @public_cocina = public_cocina
    end

    def to_xml
      pub = Nokogiri::XML('<publicObject/>').root
      pub['id'] = public_cocina.externalIdentifier
      pub['published'] = Time.now.utc.xmlschema
      pub['publishVersion'] = "cocina-models/#{Cocina::Models::VERSION}"
      pub.add_child(PublicDescMetadataService.new(public_cocina, constituents).ng_xml.root)

      new_pub = Nokogiri::XML(pub.to_xml, &:noblanks)
      new_pub.encoding = 'UTF-8'
      new_pub.to_xml
    end

    private

    attr_reader :public_cocina

    def constituents
      VirtualObject.for(druid: public_cocina.externalIdentifier)
    end
  end
end
