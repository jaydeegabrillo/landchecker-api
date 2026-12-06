require "rails_helper"

RSpec.describe UserChannel, type: :channel do
  let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }

  before { stub_connection current_user: user }

  it "confirms the subscription and streams for the logged-in person" do
    subscribe

    expect(subscription).to be_confirmed
    expect(subscription).to have_stream_for(user)
  end

  it "delivers messages broadcast to that person" do
    expect { UserChannel.broadcast_to(user, { "hello" => "world" }) }
      .to have_broadcasted_to(user).from_channel(UserChannel).with("hello" => "world")
  end

  it "rejects an anonymous visitor" do
    stub_connection current_user: nil
    subscribe

    expect(subscription).to be_rejected
  end

  it "does not stream another person's messages" do
    other = User.create!(email: "other@example.com", name: "Other", password: "password123")
    subscribe

    expect(subscription).not_to have_stream_for(other)
  end
end
