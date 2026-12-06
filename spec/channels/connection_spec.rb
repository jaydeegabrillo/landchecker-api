require "rails_helper"

RSpec.describe ApplicationCable::Connection, type: :channel do
  let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
  let(:issued) { AuthToken.issue(user) }

  it "accepts a token in the query string and identifies the user" do
    connect params: { token: issued.token }

    expect(connection.current_user).to eq(user)
  end

  it "accepts a token in an Authorization header, for clients that are not browsers" do
    connect headers: { "Authorization" => "Bearer #{issued.token}" }

    expect(connection.current_user).to eq(user)
  end

  it "accepts a visitor without a token as anonymous, for public listing updates" do
    connect

    expect(connection.current_user).to be_nil
  end

  it "rejects a garbage token" do
    expect { connect params: { token: "garbage" } }.to have_rejected_connection
  end

  it "rejects an expired token" do
    token = issued.token
    travel_to 25.hours.from_now

    expect { connect params: { token: token } }.to have_rejected_connection
  end

  it "rejects a revoked token" do
    AuthToken.revoke(AuthToken.authenticate(issued.token))

    expect { connect params: { token: issued.token } }.to have_rejected_connection
  end

  it "rejects a token whose user was deleted" do
    token = issued.token
    user.destroy!

    expect { connect params: { token: token } }.to have_rejected_connection
  end

  describe ".disconnect" do
    let(:stream) { "action_cable/#{user.to_gid_param}" }

    it "tells all of the person's open sockets to disconnect, and to reconnect by default" do
      expect { described_class.disconnect(user) }
        .to have_broadcasted_to(stream).with("type" => "disconnect", "reconnect" => true)
    end

    it "can tell the sockets not to reconnect" do
      expect { described_class.disconnect(user, reconnect: false) }
        .to have_broadcasted_to(stream).with("type" => "disconnect", "reconnect" => false)
    end
  end
end
