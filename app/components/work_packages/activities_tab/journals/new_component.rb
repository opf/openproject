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
      class NewComponent < ApplicationComponent
        include ApplicationHelper
        include OpPrimer::ComponentHelpers
        include OpTurbo::Streamable
        include WorkPackages::ActivitiesTab::StimulusControllers

        Audience = Data.define(:key, :label, :description, :icon, :highlight_class, :internal, :confirmation)
        Confirmation = Data.define(:title, :description, :button_text)

        def initialize(work_package:, filter:, last_server_timestamp:, journal: nil, form_hidden_initially: true)
          super

          @work_package = work_package
          @filter = filter
          @last_server_timestamp = last_server_timestamp
          @journal = journal
          @form_hidden_initially = form_hidden_initially
        end

        private

        attr_reader :work_package, :filter, :last_server_timestamp, :form_hidden_initially

        def journal
          @journal || Journal.new(journable: work_package)
        end

        def button_row_display_value
          form_hidden_initially ? :block : :none
        end

        def form_row_display_value
          form_hidden_initially ? :none : :block
        end

        def adding_internal_comment_allowed?
          work_package.project.internal_comments_enabled? &&
            User.current.allowed_in_project?(:add_internal_comments, work_package.project)
        end

        def comment_audiences
          @comment_audiences ||= [
            regular_audience,
            (internal_audience if adding_internal_comment_allowed?),
            *channel_audiences
          ].compact
        end

        def selecting_comment_audience?
          comment_audiences.many?
        end

        def confirmed_audiences
          comment_audiences.select(&:confirmation)
        end

        def regular_audience
          Audience.new(
            key: WorkPackages::CommentChannels::REGULAR_AUDIENCE,
            label: t("activities.work_packages.activity_tab.regular_comment"),
            description: t("activities.work_packages.activity_tab.regular_comment_description"),
            icon: :comment,
            highlight_class: nil,
            internal: false,
            confirmation: Confirmation.new(
              title: t("activities.work_packages.activity_tab.internal_comment_confirmation.title"),
              description: t("activities.work_packages.activity_tab.internal_comment_confirmation.description"),
              button_text: t("activities.work_packages.activity_tab.internal_comment_confirmation.confirm_button_text")
            )
          )
        end

        def internal_audience
          Audience.new(
            key: WorkPackages::CommentChannels::INTERNAL_AUDIENCE,
            label: t("activities.work_packages.activity_tab.internal_comment"),
            description: t("activities.work_packages.activity_tab.internal_comment_description"),
            icon: :lock,
            highlight_class: "work-packages-activities-tab-journals-new-component--journal-notes-body__internal-comment",
            internal: true,
            confirmation: nil
          )
        end

        def channel_audiences
          WorkPackages::CommentChannels.available_for(work_package:, user: User.current).map do |channel|
            Audience.new(
              key: channel.key,
              label: channel.label,
              description: channel.description,
              icon: channel.icon,
              highlight_class: "work-packages-activities-tab-journals-new-component--journal-notes-body__delivered-comment",
              internal: false,
              confirmation: Confirmation.new(
                title: channel.confirmation_title,
                description: channel.confirmation_description,
                button_text: channel.confirmation_button_text
              )
            )
          end
        end

        def comment_audience_menu_data
          {
            comment_audience_stimulus_controller("-target") => "audienceMenu",
            action: "itemActivated->#{comment_audience_stimulus_controller}#updateAudience",
            test_selector: "op-work-package-journal-comment-audience"
          }
        end

        def comment_audience_item_data(audience)
          {
            audience: audience.key,
            highlight_class: audience.highlight_class,
            internal: audience.internal,
            test_selector: "op-work-package-journal-comment-audience-#{audience.key}"
          }
        end

        def comment_audience_icon_data(target)
          { comment_audience_stimulus_controller("-target") => target }
        end

        def learn_more_static_link_url
          ::OpenProject::Static::Links.url_for(:enterprise_features, :internal_comments)
        end

        def confirm_dialog_data_attributes(audience)
          {
            comment_audience_stimulus_controller("-target") => "confirmationDialog",
            audience: audience.key
          }
        end

        def confirm_dialog_test_selector(audience)
          if audience.key == WorkPackages::CommentChannels::REGULAR_AUDIENCE
            "op-work-package-internal-comment-confirmation-dialog"
          else
            "op-work-package-comment-confirmation-dialog-#{audience.key}"
          end
        end
      end
    end
  end
end
