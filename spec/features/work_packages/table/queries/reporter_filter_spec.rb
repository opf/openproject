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

RSpec.describe "Work package filtering by reporter", :js do
  let(:project) { create(:project) }
  let(:wp_table) { Pages::WorkPackagesTable.new(project) }
  let(:filters) { Components::WorkPackages::Filters.new }
  let(:columns) { Components::WorkPackages::Columns.new }
  let(:role) { create(:project_role, permissions: %i[view_work_packages save_queries]) }

  let(:reporter) { create(:user, firstname: "Rita", lastname: "Reporter", member_with_roles: { project => role }) }
  let(:other_reporter) { create(:user, firstname: "Otto", lastname: "Other", member_with_roles: { project => role }) }

  let!(:work_package) { create(:work_package, project:, reporter:) }
  let!(:other_work_package) { create(:work_package, project:, reporter: other_reporter) }
  let!(:work_package_without_reporter) { create(:work_package, project:, reporter: nil) }

  current_user { create(:user, member_with_roles: { project => role }) }

  it "allows to show the reporter column" do
    wp_table.visit!
    wp_table.expect_work_package_listed(work_package, other_work_package, work_package_without_reporter)
    expect(page).to have_no_css("th", text: "REPORTER")

    columns.add("Reporter")

    expect(page).to have_css("th.wp-table--table-header", text: "REPORTER")
    wp_table.expect_work_package_with_attributes(work_package, reporter: reporter.name)
    wp_table.expect_work_package_with_attributes(other_work_package, reporter: other_reporter.name)
    wp_table.expect_work_package_with_attributes(work_package_without_reporter, reporter: "-")
  end

  it "filters by reporter and keeps the filter in a saved query" do
    wp_table.visit!
    wp_table.expect_work_package_listed(work_package, other_work_package, work_package_without_reporter)

    filters.open
    filters.add_filter_by("Reporter", "is (OR)", [reporter.name], "reporter")

    wp_table.ensure_work_package_not_listed!(other_work_package, work_package_without_reporter)
    wp_table.expect_work_package_listed(work_package)

    wp_table.save_as("Reporter query")
    wp_table.expect_and_dismiss_toaster(message: "Successful creation.")

    wp_table.visit_query Query.last
    wp_table.ensure_work_package_not_listed!(other_work_package, work_package_without_reporter)
    wp_table.expect_work_package_listed(work_package)

    filters.open
    filters.expect_filter_by("Reporter", "is (OR)", [reporter.name], "reporter")
    filters.remove_filter("reporter")
    filters.add_filter_by("Reporter", "is empty", nil, "reporter")

    wp_table.ensure_work_package_not_listed!(work_package, other_work_package)
    wp_table.expect_work_package_listed(work_package_without_reporter)
  end
end
