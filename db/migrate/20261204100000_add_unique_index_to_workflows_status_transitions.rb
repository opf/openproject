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

require Rails.root.join("db/migrate/migration_utils/utils")

class AddUniqueIndexToWorkflowsStatusTransitions < ActiveRecord::Migration[8.1]
  include Migration::Utils

  INDEX_NAME = "wkfs_unique_transition"

  def up
    execute <<~SQL.squish
      DELETE FROM workflows_status_transitions duplicate
      USING workflows_status_transitions original
      WHERE duplicate.workflow_id = original.workflow_id
        AND duplicate.role_id = original.role_id
        AND duplicate.old_status_id = original.old_status_id
        AND duplicate.new_status_id = original.new_status_id
        AND duplicate.author = original.author
        AND duplicate.assignee = original.assignee
        AND duplicate.id > original.id
    SQL

    add_index :workflows_status_transitions,
              %i[workflow_id role_id old_status_id new_status_id author assignee],
              unique: true, name: INDEX_NAME
  end

  def down
    remove_index_on :workflows_status_transitions, INDEX_NAME
  end
end
