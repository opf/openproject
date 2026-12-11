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

RSpec.describe Projects::EnabledModulesService, "disabling backlogs", type: :model do
  let(:project) do
    create(:project, enabled_module_names: %w[work_package_tracking board_view backlogs])
  end
  let(:user) { create(:user, member_with_permissions: { project => %i[select_project_modules] }) }

  context "when the sprint settings changed after the project was loaded" do
    before do
      project.enabled_modules.load

      other = Project.find(project.id)
      other.update_column(:settings, other.settings.merge("sprint_sharing" => "share_all_projects",
                                                          "allow_multiple_active_sprints" => true))
    end

    it "stops sharing sprints and keeps the other settings" do
      described_class.new(model: project, user:).call(module_name: "backlogs", enabled: false)

      settings = Project.find(project.id).settings

      expect(settings["sprint_sharing"]).to eq("no_sharing")
      expect(settings["allow_multiple_active_sprints"]).to be(true)
    end
  end
end
