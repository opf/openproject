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

class CreatePlannerDiscussions < ActiveRecord::Migration[8.1]
  # To-dos used to hold the messages about a text, and were shared one by one.
  def up
    create_tables
    move_messages_out_of_todos
    link_to_discussions
    stop_sharing_todos
  end

  def down
    add_reference :planner_text_anchors, :task_link,
                  foreign_key: { to_table: :planner_task_links, on_delete: :cascade }, index: { unique: true }
    execute <<~SQL.squish
      UPDATE planner_text_anchors SET task_link_id = links.id
      FROM planner_task_links links WHERE links.discussion_id = planner_text_anchors.discussion_id
    SQL
    execute "DELETE FROM planner_text_anchors WHERE task_link_id IS NULL"
    change_column_null :planner_text_anchors, :task_link_id, false
    remove_reference :planner_text_anchors, :discussion
    remove_reference :planner_task_links, :discussion

    %i[planner_message_notifications planner_participations planner_messages planner_discussions].each { drop_table it }
  end

  private

  def create_tables # rubocop:disable Metrics/AbcSize
    create_table :planner_discussions do |t|
      t.references :work_package, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: true
      t.string :title, null: false
      t.boolean :restricted, null: false, default: false
      t.datetime :resolved_at
      t.timestamps
      t.bigint :task_link_id
    end

    create_table :planner_messages do |t|
      t.references :discussion, null: false, foreign_key: { to_table: :planner_discussions, on_delete: :cascade }
      t.references :user, null: false, foreign_key: true
      t.text :text, null: false
      t.timestamps
      t.bigint :journal_id
    end

    create_table :planner_participations do |t|
      t.references :discussion, null: false, foreign_key: { to_table: :planner_discussions, on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
      t.index %i[discussion_id user_id], unique: true
    end

    create_table :planner_message_notifications do |t|
      t.references :message, null: false, foreign_key: { to_table: :planner_messages, on_delete: :cascade }
      t.references :notification, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.timestamps
    end
  end

  def move_messages_out_of_todos
    execute <<~SQL.squish
      INSERT INTO planner_discussions (work_package_id, user_id, title, restricted, resolved_at, created_at, updated_at, task_link_id)
      SELECT links.work_package_id, links.user_id, todos.subject, TRUE,
             CASE WHEN statuses.category = 'closed' THEN todos.updated_at END, links.created_at, links.updated_at, links.id
      FROM planner_task_links links
      JOIN planner_text_anchors anchors ON anchors.task_link_id = links.id
      JOIN work_packages todos ON todos.id = links.task_id
      JOIN statuses ON statuses.id = todos.status_id
      ORDER BY links.id
    SQL
    execute <<~SQL.squish
      INSERT INTO planner_messages (discussion_id, user_id, text, created_at, updated_at, journal_id)
      SELECT discussions.id, journals.user_id, journals.notes, journals.created_at, journals.updated_at, journals.id
      FROM planner_discussions discussions
      JOIN planner_task_links links ON links.id = discussions.task_link_id
      JOIN journals ON journals.journable_type = 'WorkPackage' AND journals.journable_id = links.task_id
      WHERE journals.notes <> ''
      ORDER BY discussions.id, journals.version
    SQL
    execute <<~SQL.squish
      INSERT INTO planner_messages (discussion_id, user_id, text, created_at, updated_at)
      SELECT id, user_id, title, created_at, created_at FROM planner_discussions
      WHERE id NOT IN (SELECT discussion_id FROM planner_messages)
    SQL
    execute <<~SQL.squish
      UPDATE attachments SET container_type = 'Planner::Message', container_id = messages.id
      FROM planner_messages messages
      WHERE attachments.container_type = 'Journal' AND attachments.container_id = messages.journal_id
    SQL
    execute <<~SQL.squish
      INSERT INTO planner_participations (discussion_id, user_id, created_at, updated_at)
      SELECT DISTINCT discussions.id, members.user_id, NOW(), NOW()
      FROM planner_discussions discussions
      JOIN planner_task_links links ON links.id = discussions.task_link_id
      JOIN members ON members.entity_type = 'WorkPackage' AND members.entity_id = links.task_id
      JOIN users ON users.id = members.user_id AND users.type = 'User'
      WHERE members.user_id <> links.user_id
    SQL
    remove_column :planner_messages, :journal_id
  end

  def link_to_discussions
    add_reference :planner_task_links, :discussion, foreign_key: { to_table: :planner_discussions, on_delete: :nullify }
    add_index :planner_task_links, %i[user_id discussion_id], unique: true
    add_reference :planner_text_anchors, :discussion,
                  foreign_key: { to_table: :planner_discussions, on_delete: :cascade }, index: { unique: true }

    execute <<~SQL.squish
      UPDATE planner_task_links SET discussion_id = discussions.id
      FROM planner_discussions discussions WHERE discussions.task_link_id = planner_task_links.id
    SQL
    execute <<~SQL.squish
      UPDATE planner_text_anchors SET discussion_id = discussions.id
      FROM planner_discussions discussions WHERE discussions.task_link_id = planner_text_anchors.task_link_id
    SQL
    remove_column :planner_discussions, :task_link_id
    remove_reference :planner_text_anchors, :task_link
    change_column_null :planner_text_anchors, :discussion_id, false
  end

  def stop_sharing_todos
    shares = <<~SQL.squish
      SELECT members.id FROM members
      JOIN planner_task_links links ON links.task_id = members.entity_id
      WHERE members.entity_type = 'WorkPackage'
    SQL
    execute "DELETE FROM member_roles WHERE member_id IN (#{shares})"
    execute "DELETE FROM members WHERE id IN (#{shares})"
    execute <<~SQL.squish
      DELETE FROM watchers USING planner_task_links links
      WHERE watchers.watchable_type = 'WorkPackage' AND watchers.watchable_id = links.task_id
        AND watchers.user_id <> links.user_id
    SQL
  end
end
