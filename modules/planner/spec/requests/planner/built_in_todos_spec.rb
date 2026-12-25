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

RSpec.describe "Built-in to-dos", :skip_csrf, type: :rails_request do
  let!(:task_type) { create(:type_task) }
  let!(:in_progress) { create(:status, name: "In progress") }
  let!(:open_status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let(:owner) { create(:user) }
  let!(:workspace) { Planner::ProjectService.new(owner).call.result }
  let(:to_do) { Planner::CreateTaskService.new(user: owner, project: workspace).call(subject: "Book train").result }
  let(:type) { workspace.enabled_types.first }
  let(:workflow) { type.default_variant.workflow }
  let(:form) { type.default_variant.form_configuration }
  let(:field) { WorkPackageCustomField.for_semantic_key(:day_part) }
  let(:role) { Member.find_by(project: workspace, principal: owner).roles.first }

  current_user { create(:admin) }

  def statuses_for(work_package)
    WorkPackages::UpdateContract.new(WorkPackage.find(work_package.id), owner).assignable_statuses
  end

  describe "the workflow" do
    it "only knows open and closed" do
      expect(statuses_for(to_do)).to contain_exactly(open_status, closed_status)

      call = WorkPackages::UpdateService.new(user: owner, model: to_do).call(status: in_progress)
      expect(call).to be_failure
    end

    it "does not depend on configured transitions" do
      create(:status_transition, type: task_type, role:, old_status: open_status, new_status: in_progress)
      Workflows::StatusTransition.insert_all!([{ workflow_id: workflow.id, role_id: role.id,
                                                 old_status_id: open_status.id, new_status_id: in_progress.id }])

      expect(statuses_for(to_do)).to contain_exactly(open_status, closed_status)
    end

    it "leaves other work packages to their own workflow" do
      other = create(:work_package, type: task_type, status: open_status)

      expect(statuses_for(other)).to contain_exactly(open_status)
    end
  end

  describe "the type" do
    it "is the only one in a personal workspace" do
      workspace.project_types.build(type: task_type)

      expect(workspace.save).to be(false)
      expect(workspace.reload.enabled_types).to contain_exactly(type)
    end

    it "is not available to other projects" do
      expect(ProjectType.new(project: create(:project), type:)).not_to be_valid
    end
  end

  describe "the form" do
    def form_keys = form.reload.attribute_groups.flat_map(&:attributes)

    it "only asks for the date and the day part" do
      expect(form_keys).to eq(["date", field.attribute_name])
    end

    it "is shortened for to-dos that existed before" do
      Planner::BuiltIn.unlock { form.update!(attribute_groups: [["Everything", %w[assignee priority]]]) }
      Planner::BuiltIn.remember(form_revision: nil)

      Planner::ProjectService.new(owner).call

      expect(form_keys).to eq(["date", field.attribute_name])
    end
  end

  it "cannot be changed or deleted by an administrator" do
    transition = Workflows::StatusTransition.new(workflow:, role:, old_status: open_status, new_status: in_progress)

    expect(type.update(name: "Chore")).to be(false)
    expect(type.default_variant.update(description: "Mine")).to be(false)
    expect(workflow.update(name: "Chores")).to be(false)
    expect(form.update(name: "Chores")).to be(false)
    expect(field.update(name: "Shift")).to be(false)
    expect(field.custom_options.first.update(value: "Dawn")).to be(false)
    expect(role.update(name: "Boss")).to be(false)
    expect(transition.save).to be(false)

    [type, field, role].each do |record|
      expect(record.reload.destroy).to be(false)
      expect(record.class).to exist(record.id)
    end
    expect(workflow.reload.name).to eq("To-do workflow")
  end

  it "is left out of the administration" do
    %w[/types /workflows /forms /admin/roles /admin/roles/report
       /admin/settings/work_package_custom_fields].each do |path|
      get path

      expect(response).to have_http_status(:ok), path
      expect(page).to have_no_text("To-do"), path
      expect(page).to have_no_text("My planner owner"), path
      expect(page).to have_no_text("Day part"), path
    end

    ["/types/#{type.id}/details/edit", "/workflows/#{workflow.id}/edit", "/admin/roles/#{role.id}/edit"].each do |path|
      get path
      expect(response).to have_http_status(:not_found), path
    end
  end
end
