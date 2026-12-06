class UsersController < ApplicationController
  skip_before_action :authenticate!, only: :create

  # Sign-up is public, so limit how many accounts one IP address can create.
  SIGN_UP_WINDOW = 1.hour

  rate_limit to: 10, within: SIGN_UP_WINDOW, only: :create, name: "sign-up",
             with: -> { render_rate_limited(retry_after: SIGN_UP_WINDOW) }

  before_action :authorize_self!, except: :create
  before_action :require_text_fields, only: %i[ create update ]

  TEXT_FIELDS = %w[ email name password ].freeze

  # Two requests racing past the uniqueness validation are stopped by the unique
  # index; report that as the same validation error, not a 500.
  rescue_from ActiveRecord::RecordNotUnique do
    render_error status: :unprocessable_entity, code: "validation_failed",
                 message: "Validation failed", details: { email: [ "has already been taken" ] }
  end

  def create
    user = User.new(user_params)
    user.save!

    render json: user, status: :created
  end

  def show
    render json: current_user
  end

  def update
    attributes = user_params

    # has_secure_password ignores a blank password, which would make a bad
    # request look like a success. Treat it as the validation error it is.
    if attributes.key?(:password) && attributes[:password].blank?
      current_user.errors.add(:password, :blank)
      return render_validation_errors(current_user)
    end

    current_user.update!(attributes)
    # A new password also invalidated every token (User#token_version); close the
    # sockets those tokens opened. They cannot reconnect without logging in again.
    ApplicationCable::Connection.disconnect(current_user) if current_user.saved_change_to_password_digest?
    render json: current_user
  end

  def destroy
    user = current_user
    user.destroy!
    ApplicationCable::Connection.disconnect(user, reconnect: false)
    head :no_content
  end

  private
    # params.expect lets numbers and true through (they crash password handling)
    # and silently drops arrays and objects next to valid fields, so a request
    # would look like a success with part of it ignored. Reject both up front.
    # null is not a wrong type; it stays a validation error on that field.
    def require_text_fields
      fields = params[:user]
      return unless fields.respond_to?(:key?) # a missing or non-object user is params.expect's 400

      wrong = TEXT_FIELDS.select { |name| !fields[name].nil? && !fields[name].is_a?(String) }
      return if wrong.empty?

      render_error status: :bad_request, code: "bad_request", message: "Fields must be strings: #{wrong.join(', ')}"
    end

    def user_params
      params.expect(user: [ :email, :name, :password ])
    end
end
