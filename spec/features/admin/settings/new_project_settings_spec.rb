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

RSpec.describe "New project admin settings", :js do
  shared_let(:admin) { create(:admin) }

  current_user { admin }

  it "allows admins to disable the default for internal comments" do
    visit admin_settings_new_project_path

    expect(page).to have_checked_field("Enable internal comments for new projects by default")
    uncheck "Enable internal comments for new projects by default"
    click_on "Save"

    expect_and_dismiss_flash(message: "Successful update")
    expect(page).to have_unchecked_field("Enable internal comments for new projects by default")

    RequestStore.clear!
    expect(Setting.default_projects_internal_comments?).to be(false)
  end

  it "locks the modules required by the selected default modules while editing" do
    Setting.default_projects_modules = %w[work_package_tracking]
    visit admin_settings_new_project_path

    uncheck "Enable internal comments for new projects by default"
    check "Backlogs"

    expect(page).to have_field "Boards", checked: true, disabled: true
    expect(page).to have_field "Work packages", checked: true, disabled: true
    expect(page).to have_unchecked_field "Enable internal comments for new projects by default"

    uncheck "Backlogs"

    expect(page).to have_field "Boards", checked: true, disabled: false
    expect(page).to have_field "Work packages",
                               checked: true,
                               disabled: true,
                               accessible_description: "The module is active. It cannot be disabled because Boards requires it."

    click_on "Save"

    expect_and_dismiss_flash(message: "Successful update")
    RequestStore.clear!
    expect(Setting.default_projects_modules).to include("board_view", "work_package_tracking")
    expect(Setting.default_projects_modules).not_to include("backlogs")
  end
end
