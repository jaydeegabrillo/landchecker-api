require "rails_helper"

RSpec.describe PropertyImage, type: :model do
  let(:property) { create_property }

  it "belongs to a property and needs an http(s) url" do
    expect(property.images.build(url: "https://example.com/a.jpg")).to be_valid
    expect(property.images.build(url: "")).not_to be_valid
    expect(property.images.build(url: "javascript:alert(1)")).not_to be_valid
    expect(PropertyImage.new(url: "https://example.com/a.jpg")).not_to be_valid
  end

  it "keeps a property's images in position order" do
    second = property.images.create!(url: "https://example.com/2.jpg", position: 1)
    first = property.images.create!(url: "https://example.com/1.jpg", position: 0)

    expect(property.reload.images).to eq([ first, second ])
  end

  it "is deleted with its property" do
    property.images.create!(url: "https://example.com/1.jpg")

    expect { property.destroy! }.to change(PropertyImage, :count).by(-1)
  end

  describe "Property#cover_image_url" do
    it "is the first image" do
      property.images.create!(url: "https://example.com/2.jpg", position: 1)
      property.images.create!(url: "https://example.com/1.jpg", position: 0)

      expect(property.reload.cover_image_url).to eq("https://example.com/1.jpg")
    end

    it "is a placeholder when there are no images" do
      expect(property.cover_image_url).to eq(PropertyImage::PLACEHOLDER_URL)
    end
  end
end
