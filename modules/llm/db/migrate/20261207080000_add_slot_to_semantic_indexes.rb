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

class AddSlotToSemanticIndexes < ActiveRecord::Migration[8.1]
  SLOT_COUNT = 5

  def up
    add_column :semantic_indexes, :slot, :integer

    assign_slots
    delete_semantic_indexes_without_slot

    change_column_null :semantic_indexes, :slot, false
    add_index :semantic_indexes, :slot, unique: true
    add_check_constraint :semantic_indexes, "slot BETWEEN 1 AND #{SLOT_COUNT}", name: "semantic_indexes_slot_range"
  end

  def down
    remove_column :semantic_indexes, :slot
  end

  private

  def assign_slots
    execute <<~SQL.squish
      WITH active AS (
        SELECT llm_feature_bindings.semantic_index_id
        FROM llm_feature_bindings
        WHERE llm_feature_bindings.feature_key = 'semantic_search'
      ),
      ranked AS (
        SELECT id,
               ROW_NUMBER() OVER (
                 ORDER BY (id IN (SELECT semantic_index_id FROM active)) IS TRUE DESC, updated_at DESC, id DESC
               ) AS slot
        FROM semantic_indexes
      )
      UPDATE semantic_indexes
      SET slot = ranked.slot
      FROM ranked
      WHERE semantic_indexes.id = ranked.id AND ranked.slot <= #{SLOT_COUNT}
    SQL
  end

  def delete_semantic_indexes_without_slot
    execute <<~SQL.squish
      UPDATE llm_feature_bindings
      SET semantic_index_id = NULL
      WHERE semantic_index_id IN (SELECT id FROM semantic_indexes WHERE slot IS NULL)
    SQL

    execute "DELETE FROM semantic_indexes WHERE slot IS NULL"
  end
end
