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

require "spec_helper"

RSpec.describe Projects::EnabledModulesService, type: :model do
  let(:project) { create(:project, enabled_module_names: %w[work_package_tracking activity]) }

  let(:permissions) { %i[select_project_modules] }
  let(:user) { create(:user, member_with_permissions: { project => permissions }) }
  let(:instance) { described_class.new(model: project, user:) }

  def toggle(module_name, enabled:)
    instance.call(module_name:, enabled:)
  end

  def enabled_module_names
    project.reload.enabled_module_names
  end

  it "enables a module" do
    expect(toggle("forums", enabled: true)).to be_success
    expect(enabled_module_names).to include("forums")
  end

  it "disables a module" do
    expect(toggle("activity", enabled: false)).to be_success
    expect(enabled_module_names).not_to include("activity")
  end

  it "enables the dependencies of the module" do
    project.update!(enabled_module_names: %w[activity])

    expect(toggle("gantt", enabled: true)).to be_success
    expect(enabled_module_names).to include("gantt", "work_package_tracking")
  end

  context "when the loaded modules are outdated" do
    before do
      project.enabled_modules.load
      EnabledModule.where(project:, name: "work_package_tracking").delete_all
    end

    it "works from the persisted modules" do
      expect(toggle("board_view", enabled: true)).to be_success
      expect(enabled_module_names).to include("board_view", "work_package_tracking")
    end
  end

  context "when the project holds a module that is no longer available" do
    before do
      project.update!(enabled_module_names: %w[work_package_tracking board_view backlogs])
      allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[backlogs])
    end

    it "disables a dependency of that module and keeps the module" do
      expect(toggle("board_view", enabled: false)).to be_success
      expect(enabled_module_names).not_to include("board_view")
      expect(enabled_module_names).to include("backlogs")
    end

    it "disables that module when asked to" do
      expect(toggle("backlogs", enabled: false)).to be_success
      expect(enabled_module_names).not_to include("backlogs")
    end

    it "keeps that module" do
      toggle("activity", enabled: true)

      expect(enabled_module_names).to include("backlogs", "activity")
    end
  end

  context "when enabling a module that is not available",
          with_settings: { repositories_automatic_managed_vendor: "git" } do
    before do
      allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[repository])
      allow(SCM::RepositoryFactoryService).to receive(:new).and_call_original
    end

    it "fails without enabling it" do
      result = toggle("repository", enabled: true)

      expect(result).to be_failure
      expect(result.errors.symbols_for(:enabled_modules)).to include(:inclusion)
      expect(enabled_module_names).not_to include("repository")
    end

    it "never provisions a managed repository" do
      toggle("repository", enabled: true)

      expect(SCM::RepositoryFactoryService).not_to have_received(:new)
    end
  end

  context "without the permission to select modules" do
    let(:permissions) { %i[view_project] }

    it "fails without changing the modules" do
      result = toggle("forums", enabled: true)

      expect(result).to be_failure
      expect(result.errors.symbols_for(:base)).to include(:error_unauthorized)
      expect(enabled_module_names).to contain_exactly("work_package_tracking", "activity")
    end
  end
end
