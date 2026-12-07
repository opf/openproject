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

class AddInstructionToAITextTransformRuns < ActiveRecord::Migration[8.1]
  CONSTRAINT = "ai_text_transform_runs_action_or_instruction"

  def up
    change_table :ai_text_transform_runs, bulk: true do |t|
      t.change_null :ai_text_action_id, true
      t.text :instruction
      t.references :saved_action, null: true, index: true, foreign_key: { to_table: :ai_text_actions, on_delete: :nullify }
      t.check_constraint "num_nonnulls(ai_text_action_id, instruction) = 1", name: CONSTRAINT
    end
  end

  def down
    remove_check_constraint :ai_text_transform_runs, name: CONSTRAINT
    execute "DELETE FROM ai_text_transform_runs WHERE ai_text_action_id IS NULL"

    change_table :ai_text_transform_runs, bulk: true do |t|
      t.remove_references :saved_action, foreign_key: { to_table: :ai_text_actions }, index: true
      t.remove :instruction
      t.change_null :ai_text_action_id, false
    end
  end
end
