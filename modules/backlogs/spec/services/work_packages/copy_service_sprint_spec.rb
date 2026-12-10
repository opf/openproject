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

RSpec.describe WorkPackages::CopyService, "sprint of the copy", type: :model do
  shared_let(:project) { create(:project, enabled_module_names: %w[backlogs work_package_tracking]) }
  shared_let(:user) do
    create(:user, member_with_permissions: {
             project => %i[view_work_packages add_work_packages edit_work_packages view_sprints manage_sprint_items]
           })
  end

  let(:instance) { described_class.new(user:, work_package:) }

  subject(:result) { instance.call }

  context "when the work package is in a sprint of the project" do
    let(:sprint) { create(:sprint, project:) }
    let(:work_package) { create(:work_package, project:, sprint:) }

    it "keeps the sprint", :aggregate_failures do
      expect(result).to be_success
      expect(result.result.sprint).to eq(sprint)
    end
  end

  context "when the work package is in a leftover sprint" do
    let(:leftover_sprint) { create(:sprint, project: create(:project)) }
    let(:work_package) { create(:work_package, project:, sprint: leftover_sprint) }

    it "copies the work package without the sprint", :aggregate_failures do
      expect(result).to be_success
      expect(result.result.sprint).to be_nil
      expect(work_package.reload.sprint).to eq(leftover_sprint)
    end
  end
end
