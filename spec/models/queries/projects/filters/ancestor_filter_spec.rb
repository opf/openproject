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

RSpec.describe Queries::Projects::Filters::AncestorFilter do
  describe ".key" do
    it { expect(described_class.key).to eq(:ancestor) }
  end

  describe "#type" do
    it { expect(described_class.create!(name: :ancestor).type).to eq(:list) }
  end

  describe "#apply_to" do
    shared_let(:ancestor) { create(:project) }
    shared_let(:other_ancestor) { create(:project) }
    shared_let(:invisible_ancestor) { create(:project) }
    shared_let(:child) { create(:project, parent: ancestor) }
    shared_let(:other_child) { create(:project, parent: other_ancestor) }
    shared_let(:invisible_child) { create(:project, parent: invisible_ancestor) }
    let(:instance) { described_class.create!(name: :ancestor, operator:, values:) }
    let(:operator) { "=" }

    subject { instance.apply_to(Project.all) }

    before do
      allow(Project).to receive(:visible).and_return(Project.where(id: [ancestor, other_ancestor]))
    end

    it_behaves_like "filter by project identifiers" do
      let(:project) { ancestor }
      let(:other_project) { other_ancestor }
      let(:project_records) { [child] }
      let(:other_project_records) { [other_child] }
    end

    context "with the identifier of a project the user cannot see" do
      let(:values) { [invisible_ancestor.identifier] }

      it { is_expected.to be_empty }

      it "is valid" do
        expect(instance).to be_valid
      end
    end

    context "with the identifier of a project the user cannot see and the '!' operator" do
      let(:operator) { "!" }
      let(:values) { [invisible_ancestor.identifier] }

      it "matches all projects" do
        expect(subject).to contain_exactly(ancestor, other_ancestor, invisible_ancestor,
                                           child, other_child, invisible_child)
      end
    end
  end
end
