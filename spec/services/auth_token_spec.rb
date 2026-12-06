require "rails_helper"

RSpec.describe AuthToken do
  let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
  let(:issued) { AuthToken.issue(user) }

  def valid_payload(overrides = {})
    {
      "sub" => user.id.to_s,
      "jti" => SecureRandom.uuid,
      "ver" => user.token_version,
      "iat" => Time.now.to_i,
      "exp" => 1.hour.from_now.to_i
    }.merge(overrides)
  end

  def signed(payload, key: Rails.application.key_generator.generate_key("auth-token", 32))
    JWT.encode(payload, key, "HS256")
  end

  describe ".issue and .authenticate" do
    it "round-trips to the same user and jti" do
      claims = AuthToken.authenticate(issued.token)

      expect(claims.user).to eq(user)
      expect(claims.jti).to eq(issued.jti)
      expect(claims.expires_at).to eq(issued.expires_at)
    end

    it "issues tokens that expire 24 hours later" do
      travel_to(Time.zone.local(2026, 12, 5, 10, 0, 0)) do
        expect(AuthToken.issue(user).expires_at).to eq(24.hours.from_now)
      end
    end
  end

  describe "rejection" do
    it "raises Expired once the token is past its expiry" do
      token = issued.token

      travel_to(25.hours.from_now) do
        expect { AuthToken.authenticate(token) }.to raise_error(AuthToken::Expired)
      end
    end

    it "gives each error a stable code" do
      expect(AuthToken::Expired.new.code).to eq("token_expired")
      expect(AuthToken::Invalid.new.code).to eq("invalid_token")
    end

    it "raises Invalid for a tampered payload" do
      header, _payload, signature = issued.token.split(".")
      other_payload = Base64.urlsafe_encode64(valid_payload("sub" => "999").to_json, padding: false)

      expect { AuthToken.authenticate([ header, other_payload, signature ].join(".")) }
        .to raise_error(AuthToken::Invalid)
    end

    it "raises Invalid for a token signed with another key" do
      token = signed(valid_payload, key: "x" * 32)

      expect { AuthToken.authenticate(token) }.to raise_error(AuthToken::Invalid)
    end

    it "raises Invalid for an unsigned alg:none token" do
      token = JWT.encode(valid_payload, nil, "none")

      expect { AuthToken.authenticate(token) }.to raise_error(AuthToken::Invalid)
    end

    [ nil, "", "garbage" ].each do |bad|
      it "raises Invalid for #{bad.inspect}" do
        expect { AuthToken.authenticate(bad) }.to raise_error(AuthToken::Invalid)
      end
    end

    %w[ exp sub jti ver ].each do |claim|
      it "raises Invalid for a signed token that has no #{claim} claim" do
        token = signed(valid_payload.except(claim))

        expect { AuthToken.authenticate(token) }.to raise_error(AuthToken::Invalid)
      end
    end

    it "raises Invalid for a token issued before the password was changed" do
      token = issued.token
      user.update!(password: "brand-new-pass")

      expect { AuthToken.authenticate(token) }.to raise_error(AuthToken::Invalid)
    end

    it "accepts a token issued after the password was changed" do
      user.update!(password: "brand-new-pass")

      expect(AuthToken.authenticate(AuthToken.issue(user).token).user).to eq(user)
    end

    it "keeps a token valid when only the name or email changes" do
      token = issued.token
      user.update!(name: "Jane Q", email: "jane.q@example.com")

      expect(AuthToken.authenticate(token).user).to eq(user)
    end

    it "raises Invalid for a revoked token" do
      AuthToken.revoke(AuthToken.authenticate(issued.token))

      expect { AuthToken.authenticate(issued.token) }.to raise_error(AuthToken::Invalid)
    end

    it "raises Invalid when the user no longer exists" do
      token = issued.token
      user.destroy!

      expect { AuthToken.authenticate(token) }.to raise_error(AuthToken::Invalid)
    end
  end

  describe ".from_header" do
    it "extracts the token from a Bearer header, whatever the case of the scheme" do
      expect(AuthToken.from_header("Bearer abc")).to eq("abc")
      expect(AuthToken.from_header("bearer abc")).to eq("abc")
    end

    it "returns nil when there is no usable Bearer token" do
      [ nil, "", "Bearer", "Bearer   ", "Basic dXNlcjpwYXNz" ].each do |header|
        expect(AuthToken.from_header(header)).to be_nil
      end
    end

    it "keeps everything after the scheme, so a header with two tokens fails verification later" do
      expect(AuthToken.from_header("Bearer a b")).to eq("a b")
    end
  end

  describe ".revoke" do
    it "can revoke the same token twice without raising" do
      claims = AuthToken.authenticate(issued.token)

      expect { 2.times { AuthToken.revoke(claims) } }.not_to raise_error
      expect(RevokedToken.where(jti: claims.jti).count).to eq(1)
    end

    it "deletes revoked rows that have already expired" do
      RevokedToken.create!(jti: "long-gone", expires_at: 1.hour.ago)

      AuthToken.revoke(AuthToken.authenticate(issued.token))

      expect(RevokedToken.exists?(jti: "long-gone")).to be(false)
      expect(RevokedToken.exists?(jti: issued.jti)).to be(true)
    end
  end
end
