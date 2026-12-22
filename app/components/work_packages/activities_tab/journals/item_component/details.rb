# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
# Copyright (C) 2006-2013 Jean-Philippe Lang
# Copyright (C) 2010-2013 the ChiliProject Team
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module WorkPackages
  module ActivitiesTab
    module Journals
      class ItemComponent::Details < ApplicationComponent
        include ApplicationHelper
        include AvatarHelper
        include JournalFormatter
        include WorkPackages::ActivitiesTab::SharedHelpers
        include OpPrimer::ComponentHelpers
        include OpTurbo::Streamable

        def initialize(journal:, filter:, has_unread_notifications: false)
          super

          @journal = journal
          @has_unread_notifications = has_unread_notifications
          @filter = filter
        end

        private

        attr_reader :journal, :has_unread_notifications, :filter

        def wrapper_uniq_by
          journal.id
        end

        def journal_details
          @journal_details ||= journal.details
        end

        # A formatter may render a change as nothing, so what is worth heading is
        # what comes out of them rather than what went in.
        def rendered_details
          @rendered_details ||= journal_details.filter_map { |detail| journal.render_detail(detail).presence }
        end

        def has_details?
          rendered_details.any?
        end

        def render_details_header(details_container)
          details_container.with_row(
            flex_layout: true,
            justify_content: :space_between,
            classes: "work-packages-activities-tab-journals-item-component-details--journal-details-header-container",
            data: {
              "anchor-comment-id": journal.id
            }
          ) do |header_container|
            render_header_start(header_container)
            render_header_end(header_container)
          end
        end

        def render_header_start(header_container)
          header_container.with_column(
            flex_layout: true,
            classes: "work-packages-activities-tab-journals-item-component-details--journal-details-header ellipsis",
            data: { "test-selector": "op-journal-details-header" }
          ) do |header_start_container|
            if delivery
              render_delivery_icon(header_start_container)
            else
              render_timeline_icon(header_start_container)
              render_user_avatar(header_start_container)
            end
            render_user_name_for_desktop(header_start_container)
            render_journal_type_for_desktop(header_start_container)
            render_user_name_and_time_for_mobile(header_start_container)
            render_updated_time(header_start_container)
          end
        end

        def render_timeline_icon(container)
          container.with_column(mr: 2, classes: "work-packages-activities-tab-journals-item-component-details--timeline-icon") do
            render Primer::Beta::Octicon.new(icon: "diff-modified", size: :small, "aria-label": icon_aria_label, color: :subtle)
          end
        end

        def render_delivery_icon(container)
          container.with_column(
            mr: 2,
            classes: "work-packages-activities-tab-journals-item-component-details--timeline-icon " \
                     "work-packages-activities-tab-journals-item-component-details--timeline-icon__delivery"
          ) do
            render Primer::Beta::Octicon.new(icon: delivery.icon, size: :small, "aria-label": delivery.label, color: :severe,
                                             test_selector: "op-journal-delivery-icon")
          end
        end

        def delivery
          return @delivery if defined?(@delivery)

          @delivery = delivery_cause && WorkPackages::CommentAudiences.recorded_delivery(delivery_cause)
        end

        def delivery_cause
          return @delivery_cause if defined?(@delivery_cause)

          @delivery_cause = Journal::CausedByCommentDelivery.from(journal.cause)
        end

        def changeset_data
          return {} if delivery_cause

          {
            "journal-with-changeset-updated-at": journal.updated_at.to_i,
            "journal-with-changeset-user-id": journal.user_id
          }
        end

        def render_user_avatar(container)
          container.with_column(mr: 2) do
            render Users::AvatarComponent.new(user: journal.user, show_name: false, size: :mini)
          end
        end

        def render_user_name_for_desktop(container)
          container.with_column(
            mr: 1,
            classes: "work-packages-activities-tab-journals-item-component-details--user-name ellipsis hidden-for-mobile"
          ) do
            truncated_user_name(journal.user, hover_card: true)
          end
        end

        def render_journal_type_for_desktop(container)
          container.with_column(
            mr: 1,
            classes: "work-packages-activities-tab-journals-item-component-details--journal-type hidden-for-mobile"
          ) do
            if journal.initial?
              render(Primer::Beta::Text.new(font_size: :small, color: :subtle, mt: 1)) do
                I18n.t("activities.work_packages.activity_tab.created_on")
              end
            end
          end
        end

        def render_user_name_and_time_for_mobile(container)
          container.with_column(**mobile_container_options) do |user_name_and_time_container|
            render_mobile_user_name(user_name_and_time_container)
            render_mobile_time_info(user_name_and_time_container)
          end
        end

        def mobile_container_options
          {
            mr: 1,
            classes: "work-packages-activities-tab-journals-item-component-details--user-name-container hidden-for-desktop",
            flex_layout: true
          }
        end

        def render_mobile_user_name(container)
          container.with_row(classes: "work-packages-activities-tab-journals-item-component-details--user-name ellipsis") do
            truncated_user_name(journal.user)
          end
        end

        def render_mobile_time_info(container)
          container.with_row(flex_layout: true) do |time_container|
            render_mobile_journal_type(time_container) if journal.initial?
            render_mobile_updated_time(time_container)
          end
        end

        def render_mobile_journal_type(container)
          container.with_column(mr: 1) do
            render(Primer::Beta::Text.new(font_size: :small, color: :subtle, mt: 1)) do
              I18n.t("activities.work_packages.activity_tab.created_on")
            end
          end
        end

        def render_mobile_updated_time(container)
          container.with_column do
            activity_anchor_link(journal)
          end
        end

        def render_updated_time(container)
          container.with_column(mr: 1, classes: "hidden-for-mobile") do
            activity_anchor_link(journal)
          end
        end

        def render_header_end(header_container)
          header_container.with_column(flex_layout: true) do |header_end_container|
            render_notification_bubble(header_end_container) if has_unread_notifications
          end
        end

        def render_notification_bubble(container)
          container.with_column(mr: 2) do
            render(Primer::Beta::Octicon.new(
                     :"dot-fill", # color is set via CSS as requested by UI/UX Team
                     classes: "work-packages-activities-tab-journals-item-component-details--notification-dot-icon",
                     size: :small,
                     data: { test_selector: "op-journal-unread-notification", "op-ian-center-update-immediate": true }
                   ))
          end
        end

        def icon_aria_label
          if journal.initial?
            I18n.t("activities.work_packages.activity_tab.created")
          else
            I18n.t("activities.work_packages.activity_tab.changed")
          end
        end

        def render_details(details_container)
          return if skip_rendering_details?

          details_container.with_row(flex_layout: true, pt: 1, pb: 3) do |details_container_inner|
            if journal.initial? && rendered_initial_cause.empty?
              details_container.with_row(mb: 3, font_size: :small, classes: "empty-line")
            elsif journal.initial?
              rendered_initial_cause.each { render_single_detail(details_container_inner, it) }
            else
              render_journal_details(details_container_inner)
            end
          end
        end

        def skip_rendering_details?
          journal.initial? && journal_sorting.desc? && rendered_initial_cause.empty?
        end

        # The creation entry's other details are the whole initial state, so only its cause is shown;
        # read-only attributes are written by every creation that sets them, which explains nothing.
        def rendered_initial_cause
          @rendered_initial_cause ||= journal_details
            .slice(:cause)
            .reject { |_, (_, cause)| cause["type"] == "default_attribute_written" }
            .filter_map { |detail| journal.render_detail(detail).presence }
        end

        def render_journal_details(details_container_inner)
          rendered_details.each { |rendered_detail| render_single_detail(details_container_inner, rendered_detail) }
        end

        def render_single_detail(container, rendered_detail)
          container.with_row(
            flex_layout: true,
            my: 1,
            align_items: :flex_start,
            classes: "work-packages-activities-tab-journals-item-component-details--journal-detail-container",
            data: { turbo: false, "work-package-change": delivery_cause.nil? || nil }
          ) do |detail_container|
            render_stem_line(detail_container)
            render_detail_description(detail_container, rendered_detail)
          end
        end

        def render_stem_line(container)
          container.with_column(classes: "work-packages-activities-tab-journals-item-component-details--journal-detail-stem-line")
        end

        def render_detail_description(container, rendered_detail)
          container.with_column(
            pl: 1,
            font_size: :small,
            classes: "work-packages-activities-tab-journals-item-component-details--journal-detail-description-container"
          ) do
            render(Primer::Beta::Text.new(
                     classes: "work-packages-activities-tab-journals-item-component-details--journal-detail-description",
                     data: { "test-selector": "op-journal-detail-description" }
                   )) do
              rendered_detail
            end
          end
        end

        def render_empty_line(details_container)
          details_container.with_row(my: 1, font_size: :small, classes: "empty-line")
        end
      end
    end
  end
end
