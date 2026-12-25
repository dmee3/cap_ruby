# frozen_string_literal: true

# annotaterb is only in the development group. Options live in .annotaterb.yml.
if Rails.env.development?
  require 'annotate_rb'

  AnnotateRb::Core.load_rake_tasks
end
