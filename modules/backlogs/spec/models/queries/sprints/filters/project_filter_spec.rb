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

RSpec.describe Queries::Sprints::Filters::ProjectFilter do
  describe ".key" do
    it { expect(described_class.key).to eq(:defining_workspace) }
  end

  describe "#type" do
    it { expect(described_class.create!(name: :defining_workspace).type).to eq(:list) }
  end

  describe "#apply_to" do
    shared_let(:project) { create(:project) }
    shared_let(:other_project) { create(:project) }
    shared_let(:invisible_project) { create(:project) }
    shared_let(:sprint) { create(:sprint, project:) }
    shared_let(:other_sprint) { create(:sprint, project: other_project) }
    shared_let(:invisible_sprint) { create(:sprint, project: invisible_project) }
    let(:instance) { described_class.create!(name: :defining_workspace, operator:, values:) }
    let(:operator) { "=" }

    subject { instance.apply_to(Sprint.all) }

    before do
      allow(Project).to receive(:visible).and_return(Project.where(id: [project, other_project]))
    end

    it_behaves_like "filter by project identifiers" do
      let(:project) { sprint.project }
      let(:other_project) { other_sprint.project }
      let(:project_records) { [sprint] }
      let(:other_project_records) { [other_sprint] }
    end

    context "with the identifier of a project the user cannot see" do
      let(:values) { [invisible_project.identifier] }

      it { is_expected.to be_empty }

      it "is valid" do
        expect(instance).to be_valid
      end
    end

    context "with the identifier of a project the user cannot see and the '!' operator" do
      let(:operator) { "!" }
      let(:values) { [invisible_project.identifier] }

      it { is_expected.to contain_exactly(sprint, other_sprint, invisible_sprint) }
    end
  end
end
