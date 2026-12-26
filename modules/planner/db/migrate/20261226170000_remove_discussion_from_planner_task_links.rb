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

# To-dos that were created from a discussion keep the text it is about.
class RemoveDiscussionFromPlannerTaskLinks < ActiveRecord::Migration[8.1]
  def up
    copy_text_anchors
    remove_reference :planner_task_links, :discussion
  end

  def down
    add_reference :planner_task_links, :discussion, foreign_key: { to_table: :planner_discussions, on_delete: :nullify }
    add_index :planner_task_links, %i[user_id discussion_id], unique: true
  end

  private

  def copy_text_anchors
    execute <<~SQL.squish
      INSERT INTO planner_text_anchors
        (task_link_id, journal_id, place, quote, prefix, suffix, position, source_digest, created_at, updated_at)
      SELECT links.id, anchors.journal_id, anchors.place, anchors.quote, anchors.prefix, anchors.suffix,
             anchors.position, anchors.source_digest, NOW(), NOW()
      FROM planner_task_links links
      JOIN planner_text_anchors anchors ON anchors.discussion_id = links.discussion_id
      ON CONFLICT (task_link_id) DO NOTHING
    SQL
  end
end
