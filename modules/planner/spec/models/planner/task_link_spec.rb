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

RSpec.describe Planner::TaskLink do
  let(:my_work) { create(:project) }
  let(:team_project) { create(:project) }
  let(:user) do
    create(:user, member_with_permissions: { my_work => %i[view_work_packages], team_project => %i[view_work_packages] })
  end
  let(:task) { create(:work_package, project: my_work) }
  let(:work_package) { create(:work_package, project: team_project) }
  let!(:link) { described_class.create!(user:, task:, work_package:) }

  subject(:private_tasks) { described_class.private_tasks(user:, work_package:) }

  before { user.pref.update!(planner_project_id: my_work.id) }

  it "lists the user's to-dos attached to the work package" do
    expect(private_tasks).to contain_exactly(task)
  end

  it "lists nothing for an administrator" do
    expect(described_class.private_tasks(user: create(:admin), work_package:)).to be_empty
  end

  it "leaves out to-dos moved to another project" do
    task.update_column(:project_id, team_project.id)

    expect(private_tasks).to be_empty
  end

  it "attaches a to-do to a single work package" do
    expect(described_class.new(user:, task:, work_package: create(:work_package, project: team_project))).not_to be_valid
  end

  describe ".work_packages_by_task_id" do
    subject(:work_packages) { described_class.work_packages_by_task_id(user:, tasks: [task]) }

    it "finds the work package a to-do is attached to" do
      expect(work_packages).to eq(task.id => work_package)
    end

    it "leaves out a work package the user can no longer see" do
      work_package.update_column(:project_id, create(:project).id)

      expect(work_packages).to be_empty
    end
  end

  it "goes away with the to-do, the work package or the user", :aggregate_failures do
    expect { task.destroy }.to change(described_class, :count).by(-1)

    other = described_class.create!(user:, task: create(:work_package, project: my_work), work_package:)
    expect { work_package.destroy }.to change { described_class.exists?(other.id) }.to(false)

    described_class.create!(user:, task: create(:work_package, project: my_work),
                            work_package: create(:work_package, project: team_project))
    expect { Principals::DeleteJob.perform_now(user) }.to change(described_class, :count).by(-1)
  end
end
