require "rails_helper"

RSpec.describe User, type: :model do
  def build_user(**attributes)
    User.new({ email: "jane@example.com", name: "Jane", password: "password123" }.merge(attributes))
  end

  it "is valid with an email, a name and a password of 8 or more characters" do
    expect(build_user).to be_valid
  end

  it "strips and lowercases the email" do
    expect(build_user(email: "  Jane@Example.COM ").email).to eq("jane@example.com")
  end

  it "rejects an invalid email format" do
    user = build_user(email: "not-an-email")

    expect(user).not_to be_valid
    expect(user.errors[:email]).to be_present
  end

  it "rejects a duplicate email that differs only by case" do
    build_user.save!
    duplicate = build_user(email: "JANE@example.com")

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:email]).to include("has already been taken")
  end

  it "requires a name" do
    expect(build_user(name: "")).not_to be_valid
  end

  it "rejects a name longer than 100 characters" do
    expect(build_user(name: "a" * 101)).not_to be_valid
  end

  it "rejects a password shorter than 8 characters" do
    user = build_user(password: "short12")

    expect(user).not_to be_valid
    expect(user.errors[:password]).to be_present
  end

  it "rejects a password longer than 72 bytes with a validation error instead of raising" do
    user = build_user(password: "a" * 73)

    expect(user).not_to be_valid
    expect(user.errors[:password]).to be_present
  end

  describe ".authenticate_by" do
    before { build_user.save! }

    it "returns the user for the right password, whatever the email casing" do
      user = User.authenticate_by(email: "JANE@example.com", password: "password123")

      expect(user).to be_a(User)
      expect(user.email).to eq("jane@example.com")
    end

    it "returns nil for a wrong password" do
      expect(User.authenticate_by(email: "jane@example.com", password: "wrong-password")).to be_nil
    end
  end

  describe "#token_version" do
    it "starts at 0 and does not change when the account is created" do
      expect(build_user.tap(&:save!).token_version).to eq(0)
    end

    it "goes up by one each time the password changes" do
      user = build_user.tap(&:save!)

      expect { user.update!(password: "brand-new-pass") }.to change { user.reload.token_version }.from(0).to(1)
      expect { user.update!(password: "another-new-pass") }.to change { user.reload.token_version }.from(1).to(2)
    end

    it "stays the same when only the name or email changes" do
      user = build_user.tap(&:save!)

      expect { user.update!(name: "Jane Q", email: "jane.q@example.com") }.not_to change { user.reload.token_version }
    end
  end

  describe "#as_json" do
    it "exposes only the public attributes and never the password digest" do
      user = build_user.tap(&:save!)

      expect(user.as_json.keys).to match_array(%w[ id email name created_at updated_at ])
    end
  end
end
