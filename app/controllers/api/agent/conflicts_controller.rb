# frozen_string_literal: true

module Api
  module Agent
    class ConflictsController < BaseController
      def index
        render(json: AgentConflicts.new(from: params[:from], to: params[:to]))
      rescue AgentConflicts::InvalidRange => e
        render(json: { error: e.message }, status: :unprocessable_entity)
      end
    end
  end
end
