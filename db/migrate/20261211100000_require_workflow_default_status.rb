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

class RequireWorkflowDefaultStatus < ActiveRecord::Migration[8.1]
  def up
    # The column becomes mandatory, so even an instance left without statuses needs one.
    execute <<~SQL.squish
      INSERT INTO statuses (name, position, category, created_at, updated_at)
      SELECT 'New', 1, 'to_do', NOW(), NOW()
      WHERE NOT EXISTS (SELECT 1 FROM statuses)
        AND EXISTS (SELECT 1 FROM workflows WHERE default_status_id IS NULL)
    SQL

    # A read-only status is a last resort: it keeps the upgrade going, and the admin can pick another.
    execute <<~SQL.squish
      UPDATE workflows
      SET default_status_id = COALESCE(
        (SELECT id FROM statuses WHERE is_default AND NOT is_readonly LIMIT 1),
        (SELECT id FROM statuses WHERE NOT is_readonly ORDER BY position, id LIMIT 1),
        (SELECT id FROM statuses ORDER BY position, id LIMIT 1)
      )
      WHERE default_status_id IS NULL
    SQL

    change_column_null :workflows, :default_status_id, false
  end

  def down
    change_column_null :workflows, :default_status_id, true
  end
end
