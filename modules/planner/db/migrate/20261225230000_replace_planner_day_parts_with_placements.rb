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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

class ReplacePlannerDayPartsWithPlacements < ActiveRecord::Migration[8.1]
  def up
    create_table :planner_placements do |t|
      t.references :task,
                   null: false,
                   foreign_key: { to_table: :work_packages, on_delete: :cascade },
                   index: { unique: true }
      t.string :bucket, null: false
      t.integer :position, null: false

      t.timestamps

      t.index %i[bucket position]
    end

    place_existing_todos
    delete_day_part_field
  end

  def down
    drop_table :planner_placements
  end

  private

  def place_existing_todos
    execute <<~SQL.squish
      INSERT INTO planner_placements (task_id, bucket, position, created_at, updated_at)
      SELECT id, bucket, ROW_NUMBER() OVER (PARTITION BY project_id, bucket ORDER BY due_date NULLS LAST, id DESC), NOW(), NOW()
      FROM (
        SELECT work_packages.id, work_packages.project_id, work_packages.due_date,
               CASE WHEN work_packages.due_date = CURRENT_DATE THEN 'next' ELSE 'backlog' END AS bucket
        FROM work_packages
        JOIN projects ON projects.id = work_packages.project_id
        WHERE projects.settings @> '{"personal_workspace": true}'
      ) todos
    SQL
  end

  def delete_day_part_field
    field = "SELECT id FROM custom_fields WHERE type = 'WorkPackageCustomField' AND semantic_key = 'day_part'"

    %w[custom_values customizable_journals form_configuration_attributes custom_fields_projects custom_options].each do |table|
      execute "DELETE FROM #{table} WHERE custom_field_id IN (#{field})"
    end
    execute "DELETE FROM custom_fields WHERE id IN (#{field})"
  end
end
