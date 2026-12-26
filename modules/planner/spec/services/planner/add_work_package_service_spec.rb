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

RSpec.describe Planner::AddWorkPackageService do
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
  let(:work_package) { create(:work_package, project: team_project) }
  let(:planner_project) { Planner::ProjectService.new(user).call.result }
  let(:service) { described_class.new(user:, project: planner_project) }

  subject { service.call(work_package:) }

  it "adds a to-do named after it to the backlog" do
    expect(subject).to be_success, -> { subject.message }
    expect(subject.message).to eq("Added to your backlog.")

    task = subject.result
    expect(task.subject).to eq(work_package.subject)
    expect(Planner::Placement.of(task).bucket).to eq("backlog")
    expect(Planner::TaskLink.where(user:, task:, work_package:)).to exist
  end

  context "when a to-do with its own text is about it" do
    before { service.call(work_package:, note: "Write Maya about") }

    it "still adds the work package itself" do
      expect { subject }.to change(WorkPackage, :count).by(1)
      expect(subject.result.subject).to eq(work_package.subject)
    end
  end

  context "when it is already added" do
    before { service.call(work_package:) }

    it "does not add it twice" do
      expect { subject }.not_to change(WorkPackage, :count)
      expect(subject).to be_success
      expect(subject.message).to eq(I18n.t("planner.already_added"))
    end

    context "with a note" do
      subject { service.call(work_package:, note: "Write Maya about the docs", description: "API docs") }

      it "adds a to-do about it" do
        expect { subject }.to change(WorkPackage, :count).by(1)
        expect(subject.result).to have_attributes(subject: "Write Maya about the docs",
                                                  description: "API docs")
        expect(subject.message).to eq("Added to your backlog.")
      end
    end
  end
end
