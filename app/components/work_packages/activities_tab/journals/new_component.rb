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

        Mode = Data.define(:key, :label, :icon, :highlight_class, :internal, :confirmation)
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

        def comment_modes
          @comment_modes ||= [regular_mode, (internal_mode if adding_internal_comment_allowed?), *channel_modes].compact
        end

        def selecting_comment_mode?
          comment_modes.many?
        end

        def confirmed_modes
          comment_modes.select(&:confirmation)
        end

        def regular_mode
          Mode.new(
            key: WorkPackages::CommentChannels::REGULAR_MODE,
            label: t("activities.work_packages.activity_tab.regular_comment"),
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

        def internal_mode
          Mode.new(
            key: WorkPackages::CommentChannels::INTERNAL_MODE,
            label: t("activities.work_packages.activity_tab.internal_comment"),
            icon: :lock,
            highlight_class: "work-packages-activities-tab-journals-new-component--journal-notes-body__internal-comment",
            internal: true,
            confirmation: nil
          )
        end

        def channel_modes
          WorkPackages::CommentChannels.available_for(work_package:, user: User.current).map do |channel|
            Mode.new(
              key: channel.key,
              label: channel.label,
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

        def comment_mode_menu_data
          {
            internal_comment_stimulus_controller("-target") => "modeMenu",
            action: "itemActivated->#{internal_comment_stimulus_controller}#updateInternalState",
            test_selector: "op-work-package-journal-comment-mode"
          }
        end

        def comment_mode_item_data(mode)
          {
            mode: mode.key,
            highlight_class: mode.highlight_class,
            internal: mode.internal,
            test_selector: "op-work-package-journal-comment-mode-#{mode.key}"
          }
        end

        def comment_mode_icon_data(target)
          { internal_comment_stimulus_controller("-target") => target }
        end

        def learn_more_static_link_url
          ::OpenProject::Static::Links.url_for(:enterprise_features, :internal_comments)
        end

        def confirm_dialog_data_attributes(mode)
          {
            internal_comment_stimulus_controller("-target") => "confirmationDialog",
            mode: mode.key
          }
        end

        def confirm_dialog_test_selector(mode)
          if mode.key == WorkPackages::CommentChannels::REGULAR_MODE
            "op-work-package-internal-comment-confirmation-dialog"
          else
            "op-work-package-comment-confirmation-dialog-#{mode.key}"
          end
        end
      end
    end
  end
end
