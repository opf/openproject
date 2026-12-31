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

RSpec.describe Backlogs::WorkPackages::MoveService do
  create_shared_association_defaults_for_work_package_factory

  shared_let(:project) { create(:project, enabled_module_names: %w[backlogs work_package_tracking]) }
  shared_let(:user) { create(:admin) }

  let(:source_sprint) { create(:sprint, project:) }
  let(:target_sprint) { create(:sprint, project:) }
  let!(:first_work_package) { create(:work_package, project:, sprint: source_sprint, position: 1) }
  let!(:second_work_package) { create(:work_package, project:, sprint: source_sprint, position: 2) }

  let(:instance) { described_class.new(user:) }
  let(:work_packages) { [second_work_package, first_work_package] }

  context "when moving to the top of a sprint" do
    let!(:target_work_package) { create(:work_package, project:, sprint: target_sprint, position: 1) }

    subject(:result) { instance.call(work_packages:, sprint: target_sprint, at_bottom: false) }

    it "inserts the work packages above the existing ones, keeping their order", :aggregate_failures do
      expect(result).to be_success
      expect(target_sprint.work_packages_for(project).to_a)
        .to eq([first_work_package, second_work_package, target_work_package])
    end
  end

  context "when moving to the bottom of the backlog" do
    let!(:backlog_work_package) { create(:work_package, project:, position: 1) }

    subject(:result) { instance.call(work_packages:, sprint: nil, at_bottom: true) }

    it "appends the work packages below the existing ones, keeping their order", :aggregate_failures do
      expect(result).to be_success
      expect(WorkPackage.where(project:, sprint: nil, backlog_bucket: nil).order(:position).to_a)
        .to eq([backlog_work_package, first_work_package, second_work_package])
    end
  end

  context "when a work package has no position" do
    let!(:backlog_work_package) { create(:work_package, project:, position: 1) }

    before { first_work_package.update_columns(position: nil) }

    subject(:result) { instance.call(work_packages:, sprint: nil, at_bottom: true) }

    it "keeps it after the positioned ones, as they are displayed", :aggregate_failures do
      expect(source_sprint.work_packages_for(project).to_a).to eq([second_work_package, first_work_package])

      expect(result).to be_success
      expect(WorkPackage.where(project:, sprint: nil, backlog_bucket: nil).order(:position).to_a)
        .to eq([backlog_work_package, second_work_package, first_work_package])
    end
  end

  context "when a move fails" do
    before do
      allow(WorkPackages::UpdateService).to receive(:new).and_wrap_original do |new_service, **arguments|
        if arguments[:model] == first_work_package
          instance_double(WorkPackages::UpdateService,
                          call: ServiceResult.failure(message: "Work package could not be moved."))
        else
          new_service.call(**arguments)
        end
      end
    end

    subject(:result) { instance.call(work_packages:, sprint: nil, at_bottom: false) }

    it "fails with the message of the failed move", :aggregate_failures do
      expect(result).to be_failure
      expect(result.message).to eq("Work package could not be moved.")
    end
  end
end
