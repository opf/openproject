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

  describe "deferring" do
    let(:today) { Date.new(2026, 12, 28) }

    let(:user) { project.users.first }

    before { allow(user).to receive(:today).and_return(today) }

    def defer(todo, date) = Planner::PlaceTaskService.new(work_package: todo, user:).defer(date:)

    def open_todos(on:)
      allow(user).to receive(:today).and_return(on)
      Planner::OpenTodos.new(user:, project:)
    end

    it "lists to-dos by their date, until they are on top of what is next", :aggregate_failures do
      Planner::PlaceTaskService.new(work_package: todos.first).call(to: "next")
      defer(todos.second, today + 3)
      defer(todos.third, today + 2)

      expect(open_todos(on: today).deferred.map(&:subject)).to eq(%w[c b])
      expect(open_todos(on: today + 1).buckets.last.work_packages.map(&:subject)).to eq(%w[a])

      due = open_todos(on: today + 5)
      expect(due.deferred).to be_empty
      expect(due.buckets.last.work_packages.map(&:subject)).to eq(%w[c b a])
      expect(described_class.of(todos.second).deferred_until).to be_nil
    end

    it "takes a date after today, which is forgotten when moving the to-do", :aggregate_failures do
      expect(defer(todos.first, today)).to be_failure
      expect(defer(todos.first, nil)).to be_failure
      expect(subjects_in("backlog")).to eq(%w[c b a])

      defer(todos.first, today + 1)
      expect(described_class.of(todos.first)).to have_attributes(bucket: "deferred", deferred_until: today + 1)
      Planner::PlaceTaskService.new(work_package: todos.first).call(to: "backlog")
      expect(described_class.of(todos.first)).to have_attributes(bucket: "backlog", deferred_until: nil)
    end

    it "leaves the to-dos of others deferred" do
      other = Planner::ProjectService.new(create(:user)).call.result
      defer(create_todo("x", other), today + 1)

      open_todos(on: today + 1).buckets
      expect(subjects_in("deferred", other)).to eq(%w[x])
    end
  end

  it "keeps the place of a to-do that is closed and reopened" do
    todos.second.update!(status: create(:closed_status))
    create_todo("d")
    todos.second.update!(status:)

    expect(subjects_in("backlog")).to eq(%w[d c b a])
  end
end
