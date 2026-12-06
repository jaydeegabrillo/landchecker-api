require "rails_helper"

RSpec.describe PropertyUpdatesChannel, type: :channel do
  it "lets anyone subscribe, logged in or not" do
    stub_connection current_user: nil
    subscribe

    expect(subscription).to be_confirmed
    expect(subscription).to have_stream_from("property_updates")
  end
end
