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

RSpec.describe Planner::Placement do
  let!(:status) { create(:default_status) }
  let!(:priority) { create(:default_priority) }
  let(:project) { Planner::ProjectService.new(create(:user)).call.result }
  let!(:todos) { %w[a b c].map { create_todo(it) } }

  def create_todo(subject, in_project = project)
    create(:work_package, project: in_project, type: in_project.enabled_types.first, subject:)
  end

  def subjects_in(bucket, in_project = project)
    described_class.where(bucket:, task: in_project.work_packages).order(:position).map { it.task.subject }
  end

  it "puts new to-dos on top of the backlog, however they are created" do
    expect(subjects_in("backlog")).to eq(%w[c b a])
  end

  it "leaves other work packages alone" do
    expect { create(:work_package) }.not_to change(described_class, :count)
  end

  it "appends to what is next, and returns to the top of the backlog" do
    todos.each { |todo| Planner::PlaceTaskService.new(work_package: todo).call(to: "next") }
    expect(subjects_in("next")).to eq(%w[a b c])

    Planner::PlaceTaskService.new(work_package: todos.second).call(to: "backlog")
    expect(subjects_in("next")).to eq(%w[a c])
    expect(subjects_in("backlog")).to eq(%w[b])
  end

  it "places a dropped to-do below another one or on top, without affecting others' to-dos" do
    other = Planner::ProjectService.new(create(:user)).call.result
    %w[x y].each { create_todo(it, other) }

    Planner::PlaceTaskService.new(work_package: todos.third).drop(to: "backlog", below: todos.second)
    expect(subjects_in("backlog")).to eq(%w[b c a])

    Planner::PlaceTaskService.new(work_package: todos.first).drop(to: "backlog")
    expect(subjects_in("backlog")).to eq(%w[a b c])
    expect(subjects_in("backlog", other)).to eq(%w[y x])
  end

  it "keeps the place of a to-do that is closed and reopened" do
    todos.second.update!(status: create(:closed_status))
    create_todo("d")
    todos.second.update!(status:)

    expect(subjects_in("backlog")).to eq(%w[d c b a])
  end
end
