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

RSpec.describe Planner::CreateTaskService do
  let!(:task_type) { create(:type_task) }
  let!(:status) { create(:default_status) }
  let!(:priority) { create(:default_priority) }
  let!(:role) do
    create(:project_role,
           permissions: ProjectRole::PERMISSIONS_FOR_PROJECT_CREATOR +
             %i[view_work_packages add_work_packages manage_work_package_relations])
  end
  let(:team_project) { create(:project) }
  let(:user) do
    create(:user, member_with_permissions: { team_project => %i[view_work_packages] })
  end
  let(:team_work_package) { create(:work_package, project: team_project) }
  let(:hidden_work_package) { create(:work_package) }
  let(:subject_text) { "Reply to Lena about the demo slot" }
  let(:task) { subject.result }
  let(:day_part_field) { Planner::DayPartField.find }
  let(:planner_project) { Planner::ProjectService.new(user).call.result }
  let(:service) { described_class.new(user:, project: planner_project) }

  subject { service.call(subject: subject_text, day_part: "afternoon") }

  it "creates a task in My space, due today, in the given day part" do
    expect(subject).to be_success, -> { subject.message }
    expect(task.project).to eq(planner_project)
    expect(task.type.name).to eq("To-do")
    expect(task.subject).to eq(subject_text)
    expect(task.due_date).to eq(user.today)
    expect(day_part_field.day_part_of(task)).to eq(:afternoon)
  end

  context "with a date" do
    subject { service.call(subject: subject_text, date: user.today + 3) }

    it "creates the task due that day, in the morning" do
      expect(subject).to be_success, -> { subject.message }
      expect(task.due_date).to eq(user.today + 3)
      expect(day_part_field.day_part_of(task)).to eq(:morning)
    end
  end

  context "with notes" do
    subject { service.call(subject: subject_text, description: "Ask about **slot 2**") }

    it "keeps them as the task's description" do
      expect(subject).to be_success, -> { subject.message }
      expect(task.description).to eq("Ask about **slot 2**")
    end
  end

  context "without a date" do
    subject { service.call(subject: subject_text, date: nil) }

    it "creates an undated task" do
      expect(subject).to be_success, -> { subject.message }
      expect(task.due_date).to be_nil
      expect(task.start_date).to be_nil
    end
  end

  context "with a work package" do
    subject { service.call(subject: subject_text, work_package: team_work_package) }

    it "privately attaches the to-do to it, without a relation" do
      expect(subject).to be_success
      expect(task.subject).to eq(subject_text)
      expect(Planner::TaskLink.pluck(:user_id, :task_id, :work_package_id))
        .to contain_exactly([user.id, task.id, team_work_package.id])
      expect(Relation.count).to eq(0)
    end

    context "without a text" do
      let(:subject_text) { " " }

      it "names the to-do after it" do
        expect(task.subject).to eq(team_work_package.subject)
      end
    end
  end

  context "when a work package is typed into the text" do
    let(:subject_text) { "Ask Maya ##{team_work_package.id}" }

    it "attaches the to-do to it instead of keeping its number" do
      expect(task.subject).to eq("Ask Maya")
      expect(Planner::TaskLink.find_by(task:).work_package).to eq(team_work_package)
    end
  end

  context "when a hidden work package is typed into the text" do
    let(:subject_text) { "Ask Maya ##{hidden_work_package.id}" }

    it "keeps the text and attaches nothing" do
      expect(task.subject).to eq(subject_text)
      expect(Planner::TaskLink.count).to eq(0)
    end
  end

  context "when the subject is blank" do
    let(:subject_text) { "   " }

    it "fails without creating a task" do
      expect(subject).to be_failure
      expect(WorkPackage.count).to eq(0)
    end
  end
end
