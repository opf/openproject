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

RSpec.describe "Deleting a status", :js do
  shared_let(:admin) { create(:admin) }
  shared_let(:status) { create(:status, name: "Developed") }

  current_user { admin }

  def open_delete_dialog
    visit statuses_path
    within_test_selector("status-row-#{status.id}") { click_on accessible_name: "Status actions" }
    click_link "Delete"
  end

  it "deletes the status once confirmed" do
    open_delete_dialog

    within_dialog("Delete status") { click_button "Delete permanently" }

    expect_flash(message: "Successful deletion.")
    expect(Status.exists?(status.id)).to be(false)
  end

  it "explains instead why a status in use cannot be deleted" do
    create(:work_package, status:)

    open_delete_dialog

    within_dialog("Status cannot be deleted") do
      expect(page).to have_text("1 work package still uses it.")
      expect(page).to have_link("Show work packages")
      expect(page).to have_no_button("Delete permanently")
    end
  end

  it "explains why when the status got used while its deletion was being confirmed" do
    open_delete_dialog
    create(:work_package, status:)

    within_dialog("Delete status") { click_button "Delete permanently" }

    within_dialog("Status cannot be deleted") do
      expect(page).to have_text("1 work package still uses it.")
    end
    expect(page).to have_no_selector(:dialog, "Delete status")
    expect(Status.exists?(status.id)).to be(true)
  end
end
