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

RSpec.describe Query::Results, "grouping by user and version custom fields" do
  shared_let(:admin) { create(:admin) }

  let(:type) { create(:type_task, custom_fields: [custom_field]) }
  let(:project) { create(:project, types: [type]) }
  let(:group_by) { custom_field.column_name }
  let(:query) do
    build(:query, user: admin, group_by:, show_hierarchies: false, project:).tap do |q|
      q.filters.clear
      q.sort_criteria = [[custom_field.column_name, "asc"]]
    end
  end
  let(:query_results) { described_class.new(query) }

  before do
    login_as(admin)
  end

  def wp_with_cf_value(value)
    create(:work_package, type:, project:, custom_values: { custom_field.id => value })
  end

  def group_counts
    query_results.work_package_count_by_group
  end

  shared_examples "keeps each group contiguous" do
    it "lists the work packages of a group next to each other" do
      group_ids = query_results.work_packages.map do |work_package|
        Array(work_package.custom_values.where(custom_field:).map(&:value)).sort
      end

      expect(group_ids.chunk_while { |a, b| a == b }.map(&:first)).to eq(group_ids.uniq)
    end
  end

  context "for a user custom field" do
    let(:custom_field) { create(:user_wp_custom_field) }
    let(:alice) { create(:user, firstname: "Alice", lastname: "Same") }
    let(:group) { create(:group, lastname: "Same") }
    let(:placeholder_user) { create(:placeholder_user, name: "Same") }

    before do
      wp_with_cf_value(alice.id)
      wp_with_cf_value(group.id)
      wp_with_cf_value(placeholder_user.id)
      wp_with_cf_value(placeholder_user.id)
      create(:work_package, type:, project:)
    end

    it "groups by the principal" do
      expect(group_counts).to eq(nil => 1, alice => 1, group => 1, placeholder_user => 2)
    end

    it_behaves_like "keeps each group contiguous"
  end

  context "for a multi user custom field" do
    let(:custom_field) { create(:multi_user_wp_custom_field) }
    let(:alice) { create(:user, firstname: "Alice", lastname: "A") }
    let(:bob) { create(:user, firstname: "Bob", lastname: "B") }

    before do
      wp_with_cf_value([alice.id])
      wp_with_cf_value([alice.id, bob.id])
      wp_with_cf_value([bob.id, alice.id])
      create(:work_package, type:, project:)
    end

    it "groups by the combination of principals" do
      expect(group_counts).to eq([] => 1, [alice] => 1, [alice, bob] => 2)
    end
  end

  context "for a version custom field" do
    let(:custom_field) { create(:version_wp_custom_field) }
    let(:other_project) { create(:project) }
    let(:own_version) { create(:version, project:, name: "1.0") }
    let(:shared_version) { create(:version, project: other_project, sharing: "system", name: "1.0") }
    let(:later_version) { create(:version, project:, name: "2.0") }

    before do
      wp_with_cf_value(own_version.id)
      wp_with_cf_value(shared_version.id)
      wp_with_cf_value(own_version.id)
      wp_with_cf_value(shared_version.id)
      wp_with_cf_value(later_version.id)
    end

    it "keeps versions with the same name apart" do
      expect(group_counts).to eq(own_version => 2, shared_version => 2, later_version => 1)
    end

    it_behaves_like "keeps each group contiguous"
  end

  context "for a multi version custom field" do
    let(:custom_field) { create(:multi_version_wp_custom_field) }
    let(:version_one) { create(:version, project:, name: "1.0") }
    let(:version_two) { create(:version, project:, name: "2.0") }

    before do
      wp_with_cf_value([version_two.id, version_one.id])
      wp_with_cf_value([version_one.id, version_two.id])
      wp_with_cf_value([version_two.id])
    end

    it "groups by the combination of versions" do
      expect(group_counts).to eq([version_one, version_two] => 2, [version_two] => 1)
    end
  end
end
