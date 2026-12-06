# A logged-out token. Rows are only needed until the token would have expired.
class RevokedToken < ApplicationRecord
  validates :jti, presence: true
  validates :expires_at, presence: true
end
