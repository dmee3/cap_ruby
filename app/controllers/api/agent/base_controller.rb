# frozen_string_literal: true

module Api
  module Agent
    # Deliberately not an ApiController: agents have no Devise session, so none
    # of the current_user / current_season machinery applies, and a signed-in
    # cookie mustn't get anyone in here.
    class BaseController < ActionController::API
      before_action :authenticate_agent!
      before_action :no_store

      private

      def authenticate_agent!
        expected = ENV.fetch('AGENT_API_TOKEN', nil)
        given = request.authorization.to_s[/\ABearer (\S+)\z/i, 1]
        return if expected.present? && given && ActiveSupport::SecurityUtils.secure_compare(given, expected)

        response.headers['WWW-Authenticate'] = 'Bearer'
        render(json: { error: 'Missing or invalid bearer token' }, status: :unauthorized)
      end
    end
  end
end
