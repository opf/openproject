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

RSpec.describe API::V3::WorkPackages::WorkPackageAggregationGroup do
  include API::V3::Utilities::PathHelper

  subject(:represented) { described_class.new(group_key, 2, query:, current_user:).to_json }

  let(:project) { build_stubbed(:project) }
  let(:group_key) { project }
  let(:query) { build_stubbed(:query, group_by: "project") }
  let(:current_user) { build_stubbed(:user) }

  it "represents a scalar project group with its value and links", :aggregate_failures do
    expect(represented).to be_json_eql(project.name.to_json).at_path("value")
    expect(represented).to be_json_eql(2.to_json).at_path("count")
    expect(represented).to be_json_eql(
      [{ href: api_v3_paths.project(project.id) }].to_json
    ).at_path("_links/valueLink")
    expect(represented).to be_json_eql(
      api_v3_paths.query_group_by("project").to_json
    ).at_path("_links/groupBy/href")
  end

  context "with a weighted item list custom field group", with_ee: %i[weighted_item_lists] do
    let(:custom_field) { create(:wp_custom_field, :weighted_item_list) }
    let(:query) { build_stubbed(:query) }
    let(:item) { build_stubbed(:hierarchy_item, label: "Critical", weight: 8) }
    let(:group_key) { [CustomField::Hierarchy::HierarchyItemAdapter.new(item:)] }

    before do
      allow(query)
        .to receive(:group_by_column)
        .and_return(Queries::WorkPackages::Selects::CustomFieldSelect.new(custom_field))
    end

    it "represents the item label without the weight" do
      expect(represented).to be_json_eql("Critical".to_json).at_path("value")
    end

    context "when the value is no longer available in the project" do
      let(:group_key) { [CustomField::UnavailableValue.new] }

      it "represents the placeholder" do
        expect(represented)
          .to be_json_eql(I18n.t(:label_custom_value_no_longer_available).to_json).at_path("value")
      end
    end
  end

  context "with a datetime custom field group" do
    let(:group_key) { ActiveSupport::TimeZone["UTC"].iso8601("2026-12-03T08:00:00Z") }

    it "represents the value in the format of the work package attribute" do
      expect(represented).to be_json_eql("2026-12-03T08:00:00.000Z".to_json).at_path("value")
    end
  end

  context "with a user custom field group of a group principal" do
    let(:group) { build_stubbed(:group, lastname: "Reviewers") }
    let(:group_key) { group }

    it "links to the group", :aggregate_failures do
      expect(represented).to be_json_eql("Reviewers".to_json).at_path("value")
      expect(represented).to be_json_eql([{ href: api_v3_paths.group(group.id) }].to_json).at_path("_links/valueLink")
    end
  end

  context "with a multi version custom field group" do
    let(:version_one) { build_stubbed(:version, name: "1.0") }
    let(:version_two) { build_stubbed(:version, name: "2.0") }
    let(:group_key) { [version_two, version_one] }

    it "represents all versions", :aggregate_failures do
      expect(represented).to be_json_eql("1.0, 2.0".to_json).at_path("value")
      expect(represented).to be_json_eql(
        [
          { href: api_v3_paths.version(version_two.id), title: "2.0" },
          { href: api_v3_paths.version(version_one.id), title: "1.0" }
        ].to_json
      ).at_path("_links/valueLink")
    end
  end

  context "with an unassigned group" do
    let(:group_key) { nil }

    it "represents the empty value and link" do
      expect(represented).to be_json_eql(nil.to_json).at_path("value")
      expect(represented).to be_json_eql([{ href: nil }].to_json).at_path("_links/valueLink")
    end
  end
end
