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

module AI
  module TextTransforms
    class ResultPaneComponent < ApplicationComponent
      include OpTurbo::Streamable
      include OpPrimer::ComponentHelpers
      include ResultPaneHelpers

      RESIZE_HANDLES = {
        "bottom-left" => :"op-resizer-bottom-right",
        "bottom-right" => :"op-resizer-bottom-right"
      }.freeze

      def initialize(pane:)
        super()
        @pane = pane
      end

      private

      attr_reader :pane

      def error_banner
        return if pane.rejection

        render(Primer::BaseComponent.new(tag: :div, hidden: true, mb: 3, role: :alert, classes: "op-ai-result-pane--error",
                                         test_selector: "ai-text-transform-pane-error",
                                         data: target(:error))) do
          render(Primer::Alpha::Banner.new(scheme: :danger)) do
            render(Primer::Beta::Text.new(tag: :span, data: target(:errorMessage)))
          end
        end
      end

      def wrapper_data
        {
          test_selector: "ai-text-transform-result",
          controller: STIMULUS_CONTROLLER,
          keep_open_on_submit: true,
          ai_text_transform_pane_close_form_value: CLOSE_FORM_ID,
          ai_text_transform_pane_editor_gone_value: label(:editor_gone),
          ai_text_transform_pane_selection_gone_value: label(:selection_gone),
          ai_text_transform_pane_request_failed_value: label(:request_failed),
          ai_text_transform_pane_expired_value: label(:expired),
          **action(close: "keydown.esc",
                   keepInViewport: "resize@window",
                   submitStarted: "turbo:submit-start",
                   submitEnded: "turbo:submit-end",
                   rememberFocus: "turbo:before-stream-render@document",
                   accepted: "#{AI::TextTransformPanesController::ACCEPTED_EVENT}@document",
                   applied: "#{APPLIED_EVENT}@window",
                   abandon: "pagehide@window")
        }
      end
    end
  end
end
