# frozen_string_literal: true

module Planner
  class NotificationDetailRepresenter < ::API::V3::Values::PropertyGenericRepresenter
    def initialize(discussion, self_link:)
      @discussion = discussion

      super(::API::V3::Values::PropertyModel.new(:note, discussion.title), self_link:)
    end

    link :context do
      {
        href: ::Rails.application.routes.url_helpers.details_notifications_path(**discussion.location),
        title: discussion.text_anchor.explanation
      }
    end

    private

    attr_reader :discussion
  end
end
