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

require "spec_helper"
require Rails.root.join("modules/planner/db/migrate/20261226100000_create_planner_discussions.rb")
require Rails.root.join("modules/planner/db/migrate/20261226150000_add_task_link_to_planner_text_anchors.rb")
require Rails.root.join("modules/planner/db/migrate/20261226170000_remove_discussion_from_planner_task_links.rb")
require Rails.root.join("modules/planner/db/migrate/20261226190000_add_message_to_planner_text_anchors.rb")

RSpec.describe CreatePlannerDiscussions, type: :model do
  let(:owner) { create(:user) }
  let(:colleague) { create(:user) }
  let(:work_package) { create(:work_package) }

  def migrate(direction)
    steps = [described_class, AddTaskLinkToPlannerTextAnchors, RemoveDiscussionFromPlannerTaskLinks,
             AddMessageToPlannerTextAnchors]
    steps.reverse! if direction == :down
    ActiveRecord::Migration.suppress_messages { steps.each { it.migrate(direction) } }
    [Planner::TaskLink, Planner::TextAnchor, Planner::Discussion, Planner::Message].each(&:reset_column_information)
  end

  def create_todo(subject, *messages, with_text: true, **)
    todo = create(:work_package, subject:, **)
    messages.each do |user, notes|
      todo.add_journal(user:, notes:)
      todo.save_journals
    end
    link_id = insert("planner_task_links", user_id: owner.id, task_id: todo.id, work_package_id: work_package.id)
    insert("planner_text_anchors", task_link_id: link_id, place: "description", quote: "launch", source_digest: "x") if with_text
    todo
  end

  def insert(table, **values)
    connection = ActiveRecord::Base.connection
    columns = [*values.keys, :created_at, :updated_at].join(", ")
    quoted = values.values.map { connection.quote(it) }.join(", ")
    connection.select_value("INSERT INTO #{table} (#{columns}) VALUES (#{quoted}, NOW(), NOW()) RETURNING id")
  end

  before { migrate(:down) }
  after { [Planner::TaskLink, Planner::TextAnchor].each(&:reset_column_information) }

  it "turns to-dos about a text into private discussions, and keeps the to-dos with their text", :aggregate_failures do
    todo = create_todo("Ask Maya", [owner, "Ask **Maya**"], [colleague, "On Monday"])
    image = create(:attachment, container: todo.journals.last)
    create(:member, project: todo.project, entity: todo, principal: colleague, roles: [create(:comment_work_package_role)])
    create(:watcher, watchable: todo, user: colleague)
    silent = create_todo("Without a message", status: create(:closed_status))
    plain = create_todo("Without a text", with_text: false)

    migrate(:up)

    discussion, resolved = Planner::Discussion.order(:id).to_a
    expect(discussion).to have_attributes(title: "Ask Maya", user: owner, work_package:, restricted: true, resolved?: false,
                                          participants: [colleague])
    expect(discussion.messages.map { [it.user, it.text] }).to eq([[owner, "Ask **Maya**"], [colleague, "On Monday"]])
    expect(discussion.text_anchor.quote).to eq("launch")
    expect(image.reload.container).to eq(discussion.messages.last)
    expect(resolved).to be_resolved
    expect(resolved.messages.map(&:text)).to eq(["Without a message"])
    expect(Planner::TaskLink.order(:id).map { [it.task, it.text_anchor&.quote] })
      .to eq([[todo, "launch"], [silent, "launch"], [plain, nil]])
    expect(Member.where(entity: todo)).to be_empty
    expect(todo.watchers.reload).to be_empty
  end
end
