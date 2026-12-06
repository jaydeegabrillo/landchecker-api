class User < ApplicationRecord
  PUBLIC_ATTRIBUTES = %w[ id email name created_at updated_at ].freeze

  has_secure_password

  # The properties they listed ("My listings"); deleted with the account,
  # along with everyone's saves of them.
  has_many :listings, class_name: "Property", foreign_key: :seller_id, dependent: :destroy, inverse_of: :seller
  has_many :watchlist_items, dependent: :delete_all
  has_many :watchlisted_properties, through: :watchlist_items, source: :property

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true,
                    format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true },
                    uniqueness: true
  validates :name, presence: true, length: { maximum: 100 }
  validates :password, length: { minimum: 8 }, allow_nil: true

  # A new password signs the person out everywhere: tokens carry the version they
  # were issued under (see AuthToken), so raising it makes all older ones invalid.
  before_update :raise_token_version, if: :will_save_change_to_password_digest?

  # Never expose the password digest; clients only get the public attributes.
  def as_json(options = nil)
    super((options || {}).merge(only: PUBLIC_ATTRIBUTES))
  end

  private
    def raise_token_version
      self.token_version += 1
    end
end
