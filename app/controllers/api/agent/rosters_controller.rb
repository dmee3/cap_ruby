# frozen_string_literal: true

module Api
  module Agent
    class RostersController < BaseController
      def show
        render(json: AgentRoster.new(season: params[:season]))
      rescue AgentRoster::UnknownSeason => e
        render(json: { error: e.message }, status: :unprocessable_entity)
      end
    end
  end
end
