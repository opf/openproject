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

RSpec.describe Queries::Projects::Filters::ParentFilter do
  let(:project1) { build_stubbed(:project) }
  let(:project2) { build_stubbed(:project) }

  before do
    allow(Project)
      .to receive_message_chain(:visible, :pluck)
      .with(:id)
      .and_return([project1.id, project2.id])
  end

  it_behaves_like "basic query filter" do
    let(:class_key) { :parent_id }
    let(:type) { :list_optional }
    let(:name) { Project.human_attribute_name(:parent) }

    describe "#allowed_values" do
      it "is a list of the possible values" do
        expected = [[project1.id, project1.id.to_s], [project2.id, project2.id.to_s]]

        expect(instance.allowed_values).to match_array(expected)
      end
    end
  end

  it_behaves_like "list_optional query filter" do
    let(:attribute) { :parent_id }
    let(:model) { Project }
    let(:valid_values) { [project1.id.to_s] }
    let(:invalid_values) { ["0"] }
  end

  describe "#apply_to" do
    shared_let(:parent) { create(:project) }
    shared_let(:other_parent) { create(:project) }
    shared_let(:invisible_parent) { create(:project) }
    shared_let(:child) { create(:project, parent:) }
    shared_let(:other_child) { create(:project, parent: other_parent) }
    shared_let(:invisible_child) { create(:project, parent: invisible_parent) }
    let(:instance) { described_class.create!(name: :parent_id, operator:, values:) }
    let(:operator) { "=" }

    subject { instance.apply_to(Project.all) }

    before do
      allow(Project).to receive(:visible).and_return(Project.where(id: [parent, other_parent, child, other_child]))
    end

    it_behaves_like "filter by project identifiers" do
      let(:project) { parent }
      let(:other_project) { other_parent }
      let(:project_records) { [child] }
      let(:other_project_records) { [other_child] }
    end

    context "with the identifier of a project the user cannot see" do
      let(:values) { [invisible_parent.identifier] }

      it "is invalid" do
        expect(instance).not_to be_valid
      end
    end

    context "with an identifier that does not exist" do
      let(:values) { [parent.identifier, "UNKNOWN"] }

      it "is invalid" do
        expect(instance).not_to be_valid
      end
    end

    context "with the id of a project the user cannot see" do
      let(:values) { [invisible_parent.id.to_s] }

      it "is invalid" do
        expect(instance).not_to be_valid
      end
    end

    context "with an identifier and the '!' operator" do
      let(:operator) { "!" }
      let(:values) { [parent.identifier] }

      it "matches all projects but the children" do
        expect(subject).to contain_exactly(parent, other_parent, invisible_parent,
                                           other_child, invisible_child)
      end
    end
  end
end
