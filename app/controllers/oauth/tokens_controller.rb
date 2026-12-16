# frozen_string_literal: true

module Oauth
  # Doorkeeper never expires a refresh token, and each refresh issues a new one,
  # so a stolen one could be kept alive forever. This carries the time of the
  # original sign-in from token to token and stops refreshing once it's too old.
  class TokensController < Doorkeeper::TokensController
    SIGN_IN_LASTS = 90.days

    before_action :end_old_sign_in, only: :create

    private

    # Doorkeeper answers a revoked token with the invalid_grant that tells Claude
    # to ask the person to sign in again.
    def end_old_sign_in
      refreshed_token.revoke if refreshed_token && signed_in_at <= SIGN_IN_LASTS.ago
    end

    def after_successful_authorization(context)
      super
      context.auth.token.update!(signed_in_at: signed_in_at) if refreshed_token
    end

    def signed_in_at
      refreshed_token.signed_in_at || refreshed_token.created_at
    end

    def refreshed_token
      return unless params[:grant_type] == 'refresh_token'

      @refreshed_token ||= Doorkeeper::AccessToken.by_refresh_token(params[:refresh_token].to_s)
    end
  end
end
