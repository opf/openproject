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

RSpec.describe "Work Package group by user and version fields", :js do
  let(:user) { create(:admin) }

  let(:type) { create(:type) }
  let(:project) { create(:project, types: [type]) }

  let(:wp_table) { Pages::WorkPackagesTable.new(project) }
  let(:group_by) { Components::WorkPackages::GroupBy.new }

  before do
    login_as(user)
  end

  def create_work_package(value = nil)
    create(:work_package, project:, type:, custom_values: value ? { custom_field.id => value } : {})
  end

  context "for a user custom field" do
    let(:custom_field) { create(:user_wp_custom_field, :is_for_all, name: "Reviewer", types: [type]) }
    let(:alice) { create(:user, firstname: "Alice", lastname: "Adams") }
    let(:group) { create(:group, lastname: "Reviewers") }

    let!(:work_packages) do
      [create_work_package, create_work_package(alice.id), create_work_package(group.id), create_work_package(group.id)]
    end

    it "groups the work packages by principal" do
      wp_table.visit!
      wp_table.expect_work_package_listed(*work_packages)

      group_by.enable_via_menu "Reviewer"
      loading_indicator_saveguard

      group_by.expect_number_of_groups 3
      group_by.expect_grouped_by_value "-", 1
      group_by.expect_grouped_by_value alice.name, 1
      group_by.expect_grouped_by_value "Reviewers", 2
    end
  end

  context "for a multi version custom field" do
    let(:custom_field) { create(:multi_version_wp_custom_field, :is_for_all, name: "Releases", types: [type]) }
    let(:version_one) { create(:version, project:, name: "1.0") }
    let(:version_two) { create(:version, project:, name: "2.0") }

    let!(:work_packages) do
      [
        create_work_package([version_one.id]),
        create_work_package([version_two.id, version_one.id]),
        create_work_package([version_one.id, version_two.id])
      ]
    end

    it "groups the work packages by the combination of versions" do
      wp_table.visit!
      wp_table.expect_work_package_listed(*work_packages)

      group_by.enable_via_menu "Releases"
      loading_indicator_saveguard

      group_by.expect_number_of_groups 2
      group_by.expect_grouped_by_value "1.0", 1
      group_by.expect_grouped_by_value "1.0, 2.0", 2
    end
  end
end
