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

RSpec.describe "Work package table project column", :js do
  let(:project) { create(:project, name: "Alpha") }
  let!(:other_project) { create(:project, name: "Beta") }
  let(:permissions) { %i[view_work_packages edit_work_packages move_work_packages add_work_packages] }
  let(:user) do
    create(:user, member_with_permissions: { project => permissions, other_project => permissions })
  end
  let!(:work_package) { create(:work_package, project:) }
  let(:wp_table) { Pages::WorkPackagesTable.new(project) }
  let!(:query) do
    create(:query, user:, project:, column_names: %w[id subject project])
  end

  before do
    login_as(user)
    wp_table.visit_query(query)
    wp_table.expect_work_package_listed(work_package)
  end

  it "closes the dropdown on the first Escape and cancels editing on the second" do
    field = wp_table.edit_field(work_package, :project)
    field.expect_text project.name

    field.activate!
    expect(page).to have_css(".ng-dropdown-panel .ng-option", text: other_project.name)

    field.cancel_by_escape
    expect(page).to have_no_css(".ng-dropdown-panel")
    field.expect_active!

    field.cancel_by_escape
    field.expect_inactive!
    field.expect_text project.name
    expect(work_package.reload.project).to eq(project)
  end
end
