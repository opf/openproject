# frozen_string_literal: true

module Planner
  # What a to-do or a thread is about: a work package, a passage of its texts, or both.
  class ContextComponent < ApplicationComponent
    def initialize(work_package: nil, text_anchor: nil, show_subject: true)
      super()

      @work_package = work_package
      @text_anchor = text_anchor
      @show_subject = show_subject
    end

    def render? = work_package.present? || text_anchor.present?

    private

    attr_reader :work_package, :text_anchor, :show_subject

    def path
      return work_package_path(work_package) unless text_anchor

      shown = text_anchor.shown_with
      # Without the project, a redirect would lose which text to open.
      project_work_package_path(shown.work_package.project, shown.work_package, "activity",
                                planner_discussion: shown.key, planner_message: text_anchor.message_id,
                                anchor: ("comment-#{shown.journal_id}" if shown.journal_id))
    end
  end
end
