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

RSpec.describe Planner::ProjectService do
  let!(:task) { create(:type_task) }
  let!(:milestone) { create(:type_milestone) }
  let!(:role) do
    create(:project_role, permissions: ProjectRole::PERMISSIONS_FOR_PROJECT_CREATOR + %i[view_work_packages])
  end
  let(:user) { create(:user) }
  let(:project) { subject.result }
  let(:day_part) { WorkPackageCustomField.for_semantic_key(:day_part) }

  subject { described_class.new(user).call }

  it "creates a private project the user is a member of" do
    expect(subject).to be_success, -> { subject.errors.full_messages.to_sentence }
    expect(project).not_to be_public
    expect(project.users).to contain_exactly(user)
    expect(Member.find_by(project:, principal: user).roles.map(&:name)).to eq(["My planner owner"])
  end

  it "lets the user work with their to-dos" do
    expect(subject).to be_success
    expect(user.allowed_in_project?(:edit_work_packages, project)).to be(true)
    expect(user.allowed_in_project?(:delete_work_packages, project)).to be(true)
    expect(Project.allowed_to(user, :add_work_packages)).to include(project)
    expect(user.allowed_in_project?(:manage_work_package_relations, project)).to be(false)
  end

  it "enables a fixed set of modules and to-dos as the only type" do
    expect(project.enabled_module_names).to contain_exactly("work_package_tracking", "board_view", "meetings", "documents")
    expect(project.wiki).to be_enabled
    expect(project.enabled_types.map(&:name)).to eq(["To-do"])
  end

  it "lets the user create boards" do
    create(:default_status)
    call = Boards::StatusBoardCreateService.new(user:).call(project:, name: "My board", attribute: "status")

    expect(call).to be_success, -> { call.message }
    expect(Boards::Grid.where(project:).map(&:name)).to eq(["My board"])
  end

  it "makes the Day part field available to the project's tasks only" do
    expect(subject).to be_success
    expect(day_part.possible_values.map(&:value)).to eq(%w[Morning Afternoon Evening])

    expect(WorkPackage.new(project:, type: project.enabled_types.first).available_custom_fields).to include(day_part)
    expect(WorkPackage.new(project: create(:project, types: [task]), type: task).available_custom_fields)
      .not_to include(day_part)
  end

  it "remembers the project in the user's preferences" do
    expect(subject).to be_success
    expect(user.reload.pref.planner_project_id).to eq(project.id)
  end

  context "when the instance already has a field named Day part" do
    let!(:own_field) { create(:list_wp_custom_field, name: "Day part") }

    it "creates its own field next to it" do
      expect(subject).to be_success, -> { subject.errors.full_messages.to_sentence }
      expect(day_part).not_to eq(own_field)
      expect(day_part.name).to eq("Day part (My planner)")
    end
  end

  context "when the first user speaks another language than the instance", with_settings: { default_language: "en" } do
    subject { I18n.with_locale(:de) { described_class.new(user).call } }

    before { I18n.backend.store_translations(:de, planner: { day_part: { name: "Tageszeit" } }) }
    after { I18n.backend.reload! }

    it "names the shared field in the instance's language" do
      expect(subject).to be_success
      expect(day_part.name).to eq("Day part")
    end
  end

  context "when called again" do
    let!(:first_project) { described_class.new(user).call.result }

    it "returns the same project" do
      expect { subject }.not_to change(Project, :count)
      expect(project).to eq(first_project)
    end
  end

  context "when the project was created with fewer capabilities" do
    let!(:first_project) { described_class.new(user).call.result }
    let(:owner_role) { Member.find_by(project: first_project, principal: user).roles.first }

    before do
      first_project.update!(enabled_module_names: %w[work_package_tracking])
      first_project.wiki.update!(enabled: false)
      Planner::BuiltIn.unlock { owner_role.remove_permission!(:view_meetings, :edit_wiki_pages) }
    end

    it "adds the missing ones" do
      expect(project).to eq(first_project)
      expect(project.reload.enabled_module_names).to match_array(described_class::MODULES)
      expect(project.wiki.reload).to be_enabled
      expect(owner_role.reload.permissions).to include(:view_meetings, :edit_wiki_pages)
    end
  end

  context "when the project was created before to-dos had their own type" do
    let!(:first_project) { described_class.new(user).call.result }
    let!(:to_do) { create(:work_package, project: first_project, type: first_project.enabled_types.first) }

    before do
      first_project.project_types.update_all(type_id: task.id, variant_id: task.default_variant.id)
      to_do.update_column(:type_id, task.id)
    end

    it "turns its work packages into to-dos" do
      expect(project.reload.enabled_types.map(&:name)).to eq(["To-do"])
      expect(to_do.reload.type.name).to eq("To-do")
    end
  end

  context "when the project still has its former name" do
    let!(:first_project) { described_class.new(user).call.result.tap { it.update!(name: "My work") } }

    it "renames it" do
      expect(project).to eq(first_project)
      expect(project.reload.name).to eq("My space")
    end
  end

  context "when the instance already has a type named To-do" do
    let!(:own_type) { create(:type, name: "to-do") }

    it "creates its own next to it" do
      expect(project.enabled_types.map(&:name)).to eq(["To-do (My planner)"])
    end
  end

  context "when the user left their project" do
    let!(:first_project) { described_class.new(user).call.result }

    before { Member.where(project: first_project, principal: user).destroy_all }

    it "creates a new one" do
      expect(project).not_to eq(first_project)
      expect(project.users).to contain_exactly(user)
    end
  end

  context "when another user already has a project" do
    let!(:other_project) { described_class.new(create(:user)).call.result }

    it "shares the field and type but not the project" do
      expect { subject }
        .not_to change { [WorkPackageCustomField.count, Type.count, Workflow.count, FormConfiguration.count, Role.count] }
      expect(project).not_to eq(other_project)
      expect(project.enabled_types).to match_array(other_project.enabled_types)
    end
  end
end
