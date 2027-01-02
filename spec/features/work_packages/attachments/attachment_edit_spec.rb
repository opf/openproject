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

RSpec.describe "Edit the name and description of a work package attachment", :js do
  shared_let(:project) { create(:project) }
  shared_let(:work_package) { create(:work_package, project:) }
  shared_let(:editor) { create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages] }) }
  shared_let(:viewer) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

  let!(:attachment) do
    create(:attachment, container: work_package, author: editor, filename: "image.png", content_type: "image/png")
  end
  let(:wp_page) { Pages::FullWorkPackage.new(work_package, project) }
  let(:list_item) { page.find("[data-test-selector='op-attachment-list-item']", text: attachment.filename) }

  context "with permission to edit the work package" do
    before do
      login_as editor
      wp_page.visit_tab!("files")
    end

    it "renames the file and adds a description, keeping the extension" do
      list_item.hover
      list_item.find(:button, accessible_name: "Edit image.png").click

      within_test_selector("op-attachment-edit-modal") do
        expect(page).to have_test_selector("op-attachment-edit-modal--extension", text: ".png")
        expect(page).to have_field("File name", with: "image")

        fill_in "File name", with: "login error"
        fill_in "Description", with: "Error shown after the login"
        click_on "Save"
      end

      expect(page).not_to have_test_selector("op-attachment-edit-modal")
      expect(page).to have_test_selector("op-files-tab--file-list-item-title", text: "login_error.png")
      expect(page).to have_test_selector("op-files-tab--file-list-item-description", text: "Error shown after the login")

      expect(attachment.reload)
        .to have_attributes(filename: "login_error.png", stored_filename: "image.png",
                            description: "Error shown after the login")
    end
  end

  context "with permission to view the work package only" do
    before do
      login_as viewer
      wp_page.visit_tab!("files")
    end

    it "offers no edit button" do
      list_item.hover

      expect(list_item).to have_no_button("Edit image.png")
    end
  end
end
