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
      class Instruction < Section
        def render?
          pane.instruction_pane?
        end

        private

        def composing?
          state == "composing"
        end

        def run_form(test_selector:)
          pane_form(id: RUN_FORM_ID, url: ai_text_transform_panes_path, method: :post, fields: run_fields) do
            render(
              Primer::Alpha::TextArea.new(
                name: :instruction,
                label: label(:instruction_label),
                visually_hide_label: true,
                value: pane.instruction,
                placeholder: label(:instruction_placeholder),
                rows: 3,
                full_width: true,
                required: true,
                maxlength: AI::TextTransformRun::MAX_INSTRUCTION_LENGTH,
                data: {
                  test_selector:,
                  **target(:instructionField),
                  **action(instructionChanged: "input",
                           runInstruction: %w[keydown.ctrl+enter keydown.meta+enter])
                }
              )
            )
          end
        end

        def run_fields
          rerun_of = pane.rerun_of
          rerun_of ? form_params.merge(rerun_of:) : form_params.merge(input: pane.compose_input)
        end
      end
    end
  end
end
