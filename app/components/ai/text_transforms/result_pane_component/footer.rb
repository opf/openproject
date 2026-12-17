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
    class ResultPaneComponent
      class Footer < Section
        COPY_CONTROLLER = "ai-text-transform-copy"

        private

        def variant
          done? && pane.copy_only? ? "copy_only" : state
        end

        def copy_button
          copy = Primer::Beta::ClipboardCopy.new(
            value: pane.applicable_text,
            classes: "Button Button--primary Button--medium",
            data: { controller: COPY_CONTROLLER, action: "clipboard-copy->#{COPY_CONTROLLER}#copied" }
          )
          render(copy) do
            content_tag(:span, class: "Button-content") do
              content_tag(:span, copy_labels, class: "Button-label op-ai-result-pane--copy-label")
            end
          end
        end

        def copy_labels
          content_tag(:span, label(:copy), data: { "#{COPY_CONTROLLER}-target": "label" }) +
            content_tag(:span, label(:copied), class: "v-hidden", data: { "#{COPY_CONTROLLER}-target": "copiedLabel" })
        end

        def state_data
          {
            **target(:state),
            state:,
            run: pane.run&.uuid,
            seq: pane.last_seq,
            request_id: pane.request_id,
            poll_url:
          }
        end

        def poll_url
          ai_text_transform_pane_path(pane.uuid, **form_params) if pane.run
        end

        def form_params
          { request_id: pane.request_id, scope: pane.scope, **pane.context_ids }
        end

        def pane_form(id:, url:, method:, fields: form_params)
          form_with(url:, method:, id:) do
            safe_join(fields.map { |name, value| hidden_field_tag(name, value, id: nil) })
          end
        end
      end
    end
  end
end
