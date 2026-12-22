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
require "contracts/shared/model_contract_shared_context"

RSpec.describe Projects::EnabledModulesContract do
  include_context "ModelContract shared context"

  let(:project) { build_stubbed(:project, enabled_module_names: enabled_modules) }
  let(:enabled_modules) { %w[work_package_tracking activity] }
  let(:permissions) { %i[select_project_modules] }
  let(:contract) { described_class.new(project, current_user) }

  let(:current_user) { build_stubbed(:user) }

  before do
    mock_permissions_for(current_user) do |mock|
      mock.allow_in_project *permissions, project:
    end
  end

  describe "#valid?" do
    it_behaves_like "contract is valid"

    context "when an unregistered module is added" do
      let(:project) { create(:project, enabled_module_names: %w[work_package_tracking]) }

      before { project.enabled_module_names = %w[work_package_tracking no_such_module] }

      it_behaves_like "contract is invalid", enabled_modules: :inclusion
    end

    context "when a registered module that is not available is added" do
      let(:project) { create(:project, enabled_module_names: %w[work_package_tracking]) }

      before do
        allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[activity])

        project.enabled_module_names = %w[work_package_tracking activity]
      end

      it_behaves_like "contract is invalid", enabled_modules: :inclusion
    end

    context "when the project already holds an unregistered module" do
      let(:project) { create(:project, enabled_module_names: %w[work_package_tracking]) }

      before do
        EnabledModule.create!(project:, name: "module_removed_long_ago")
        project.reload

        project.enabled_module_names = project.enabled_module_names + %w[activity]
      end

      it_behaves_like "contract is valid"
    end

    context "when the user lacks the select_project_modules permission" do
      let(:permissions) { %i[] }

      it_behaves_like "contract is invalid", base: :error_unauthorized
    end
  end
end
