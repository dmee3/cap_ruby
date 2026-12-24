# frozen_string_literal: true

# Who is on staff in a season, for Claude's connector (McpTools::ListStaff).
# This reaches a model provider, so think twice before adding a field.
class AgentStaff < AgentRoster
  ROLES = %w[staff coordinator admin].freeze

  def as_json(*)
    { season: @season.year, staff: memberships.map { |membership| member_json(membership) } }.as_json
  end

  private

  # Staff with no ensemble fall out of an ensemble filter on purpose: it answers
  # who covers that ensemble.
  def memberships
    scope = @season.seasons_users.where(role: ROLES)
    scope = scope.where(ensemble: @ensemble) if @ensemble
    scope.joins(:user).includes(:user).merge(User.order(:first_name, :last_name, :id))
  end

  def member_json(membership)
    {
      name: membership.user.full_name,
      role: membership.role,
      ensemble: membership.ensemble,
      section: membership.section
    }
  end
end
