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

RSpec.describe Sprints::Scopes::Leftover do
  let(:sprint_sharing) { "no_sharing" }
  let(:project) { create(:project, sprint_sharing:) }
  let(:other_project) { create(:project) }
  let!(:own_sprint) { create(:sprint, project:) }

  subject { Sprint.leftover_for(project) }

  it "resolves in a single query" do
    expect { subject.load }.to have_a_query_limit(1)
  end

  context "when the project does not receive sprints" do
    context "without work packages in foreign sprints" do
      let!(:work_package) { create(:work_package, project:, sprint: own_sprint) }

      it { is_expected.to be_empty }
    end

    context "with work packages in sprints of another project" do
      let!(:in_planning_sprint) { create(:sprint, :in_planning, project: other_project) }
      let!(:active_sprint) { create(:sprint, :active, project: other_project) }
      let!(:completed_sprint) { create(:sprint, :completed, project: other_project) }

      before do
        create(:work_package, project:, sprint: in_planning_sprint)
        create(:work_package, project:, sprint: active_sprint)
        create(:work_package, project:, sprint: completed_sprint)
      end

      it "returns the foreign sprints that are not completed" do
        expect(subject).to contain_exactly(in_planning_sprint, active_sprint)
      end
    end

    context "with a foreign sprint holding only work packages of other projects" do
      let!(:foreign_sprint) { create(:sprint, project: other_project) }
      let!(:work_package) { create(:work_package, project: other_project, sprint: foreign_sprint) }

      it { is_expected.to be_empty }
    end
  end

  context "when the project receives sprints" do
    let(:sprint_sharing) { "receive_shared" }
    let(:global_sharer) { create(:project, sprint_sharing: "share_all_projects") }
    let!(:global_sprint) { create(:sprint, project: global_sharer) }

    context "with work packages in sprints of its sprint source" do
      let!(:work_package) { create(:work_package, project:, sprint: global_sprint) }

      it { is_expected.to be_empty }
    end

    context "with work packages in its own sprint" do
      let!(:work_package) { create(:work_package, project:, sprint: own_sprint) }

      it "returns the own sprint" do
        expect(subject).to contain_exactly(own_sprint)
      end
    end

    context "with a closer subproject-sharing ancestor" do
      let(:subproject_sharer) { create(:project, sprint_sharing: "share_subprojects") }
      let(:project) { create(:project, parent: subproject_sharer, sprint_sharing:) }
      let!(:subproject_sprint) { create(:sprint, project: subproject_sharer) }

      before do
        create(:work_package, project:, sprint: subproject_sprint)
        create(:work_package, project:, sprint: global_sprint)
      end

      it "returns the sprint of the global sharer" do
        expect(subject).to contain_exactly(global_sprint)
      end
    end
  end
end
