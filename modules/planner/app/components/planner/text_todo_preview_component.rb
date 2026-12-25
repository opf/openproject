# frozen_string_literal: true

module Planner
  class TextTodoPreviewComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    def initialize(link:)
      super()
      @link = link
    end

    private

    attr_reader :link

    delegate :task, to: :link, private: true

    def messages = @messages ||= TextTodoMessagesComponent.messages_of(task)

    def latest_message
      return if messages.empty? || (messages.one? && MessageTitle.names?(task, messages.first))

      helpers.strip_tags(helpers.format_text(messages.last, :notes)).squish.truncate(140)
    end

    def summary
      [
        (t("planner.planned_for", date: helpers.format_date(task.due_date)) if task.due_date),
        (t("planner.text_todo.messages", count: messages.size) if messages.many?)
      ].compact.join(" · ")
    end
  end
end
