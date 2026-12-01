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

class AddDefaultStatusToWorkflows < ActiveRecord::Migration[8.1]
  def up
    add_reference :workflows, :default_status,
                  foreign_key: { to_table: :statuses, on_delete: :restrict }, index: true, null: true

    execute <<~SQL.squish
      UPDATE workflows
      SET default_status_id = (SELECT id FROM statuses WHERE is_default LIMIT 1)
    SQL

    execute <<~SQL.squish
      INSERT INTO workflows_status_transitions (workflow_id, role_id, old_status_id, new_status_id, author, assignee)
      SELECT DISTINCT workflows.id, transitions.role_id, workflows.default_status_id, workflows.default_status_id,
                      false, false
      FROM workflows
      INNER JOIN workflows_status_transitions transitions ON transitions.workflow_id = workflows.id
      WHERE workflows.default_status_id IS NOT NULL
        AND NOT EXISTS (
          SELECT 1 FROM workflows_status_transitions existing
          WHERE existing.workflow_id = workflows.id
            AND existing.role_id = transitions.role_id
            AND existing.old_status_id = workflows.default_status_id
            AND existing.new_status_id = workflows.default_status_id
            AND existing.author = false
            AND existing.assignee = false
        )
    SQL
  end

  def down
    remove_reference :workflows, :default_status
  end
end
