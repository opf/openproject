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

        def comment_audiences
          @comment_audiences ||= WorkPackages::CommentAudiences.available_for(work_package:, user: User.current)
        end

        def selecting_comment_audience?
          comment_audiences.many?
        end

        def confirmed_audiences
          return [] unless comment_audiences.any?(&:internal?)

          comment_audiences.select(&:confirmation)
        end

        def helped_audiences
          comment_audiences.select(&:help_url)
        end

        def audience_details
          return [] unless selecting_comment_audience?

          comment_audiences.filter_map do |audience|
            details = audience.composer_details(work_package:)
            [audience, details] if details&.render?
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
            highlight_class: highlight_class(audience),
            internal: audience.internal?,
            test_selector: "op-work-package-journal-comment-audience-#{audience.key}"
          }
        end

        def highlight_class(audience)
          return unless audience.highlight

          "work-packages-activities-tab-journals-new-component--journal-notes-body__#{audience.highlight}-comment"
        end

        def comment_audience_icon_data(target)
          { comment_audience_stimulus_controller("-target") => target }
        end

        def confirm_dialog_data_attributes(audience)
          {
            comment_audience_stimulus_controller("-target") => "confirmationDialog",
            audience: audience.key
          }
        end

        def confirm_dialog_test_selector(audience)
          "op-work-package-comment-confirmation-dialog-#{audience.key}"
        end
      end
    end
  end
end
