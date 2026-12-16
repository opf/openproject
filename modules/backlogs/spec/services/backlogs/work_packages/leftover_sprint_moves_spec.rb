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

require "rails_helper"

RSpec.describe "Moving work packages within and into leftover sprints" do # rubocop:disable RSpec/DescribeClass
  create_shared_association_defaults_for_work_package_factory

  shared_let(:project) { create(:project, enabled_module_names: %w[backlogs work_package_tracking]) }
  shared_let(:foreign_project) { create(:project, enabled_module_names: %w[backlogs work_package_tracking]) }

  let(:user) do
    create(:user, member_with_permissions: { project => %i[view_work_packages view_sprints manage_sprint_items] })
  end

  let(:leftover_sprint) { create(:sprint, project: foreign_project) }
  let!(:first_leftover_work_package) { create(:work_package, project:, sprint: leftover_sprint, position: 1) }
  let!(:second_leftover_work_package) { create(:work_package, project:, sprint: leftover_sprint, position: 2) }

  def leftover_order
    leftover_sprint.work_packages_for(project).to_a
  end

  describe Backlogs::WorkPackages::UpdateService do
    def move(work_package, **)
      described_class.new(user:, work_package:).call(**)
    end

    it "refuses to reorder a work package within a leftover sprint", :aggregate_failures do
      result = move(second_leftover_work_package, list_type: "sprint", list_id: leftover_sprint.id, position: 1)

      expect(result).to be_failure
      expect(result.message).to eq(I18n.t("backlogs.work_packages.update_service.leftover_target"))
      expect(leftover_order).to eq([first_leftover_work_package, second_leftover_work_package])
    end

    it "refuses to move a work package into a leftover sprint", :aggregate_failures do
      backlog_work_package = create(:work_package, project:)

      result = move(backlog_work_package, list_type: "sprint", list_id: leftover_sprint.id, position: 1)

      expect(result).to be_failure
      expect(backlog_work_package.reload.sprint).to be_nil
    end

    it "keeps reordering within a regular sprint of the project", :aggregate_failures do
      sprint = create(:sprint, project:)
      first = create(:work_package, project:, sprint:, position: 1)
      second = create(:work_package, project:, sprint:, position: 2)

      result = move(second, list_type: "sprint", list_id: sprint.id, position: 1)

      expect(result).to be_success
      expect(sprint.work_packages_for(project).to_a).to eq([second, first])
    end
  end

  describe Backlogs::WorkPackages::BatchUpdateService do
    it "refuses to reorder work packages within a leftover sprint", :aggregate_failures do
      result = described_class
                 .new(user:, work_packages: [second_leftover_work_package])
                 .call(list_type: "sprint", list_id: leftover_sprint.id, prev_id: "")

      expect(result).to be_failure
      expect(leftover_order).to eq([first_leftover_work_package, second_leftover_work_package])
    end
  end
end
