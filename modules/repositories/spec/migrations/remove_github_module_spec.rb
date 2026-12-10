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
require Rails.root.join("modules/repositories/db/migrate/20261210133700_remove_github_module")

RSpec.describe RemoveGithubModule, type: :model do
  def migrate(direction)
    ActiveRecord::Migration.suppress_messages { described_class.migrate(direction) }
  end

  let!(:role) { create(:project_role, permissions: %i[view_work_packages show_repository_content]) }
  let!(:project) { create(:project, enabled_module_names: %w[work_package_tracking repositories]) }

  before do
    role.add_permission!(:show_github_content)
    project.enabled_modules.create!(name: "github")
    Setting.default_projects_modules = %w[work_package_tracking repositories github]
  end

  def enabled_module_names = EnabledModule.where(project:).pluck(:name)
  def permissions = RolePermission.where(role:).pluck(:permission)

  it "removes the GitHub permission, project module and default module" do
    migrate(:up)

    expect(permissions).to include("show_repository_content")
    expect(permissions).not_to include("show_github_content")
    expect(enabled_module_names).to contain_exactly("work_package_tracking", "repositories")
    expect(Setting.find_by(name: "default_projects_modules").value).to eq(%w[work_package_tracking repositories])
  end
end
