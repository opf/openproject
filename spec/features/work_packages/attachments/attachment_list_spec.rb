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

RSpec.describe "Work package attachment list", :js,
               with_settings: { date_format: "%Y-%m-%d", time_format: "%H:%M" } do
  shared_let(:project) { create(:project) }
  shared_let(:work_package) { create(:work_package, project:) }
  shared_let(:user) do
    create(:user,
           firstname: "Alice",
           lastname: "Example",
           preferences: { time_zone: "Etc/UTC" },
           member_with_permissions: { project => %i[view_work_packages edit_work_packages] })
  end

  let!(:image) do
    create(:attachment,
           container: work_package,
           author: user,
           file: Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/image.png"), "image/png", true),
           created_at: Time.zone.parse("2026-03-04 15:05:00 UTC"))
  end
  let!(:document) do
    create(:attachment, container: work_package, author: user, filename: "notes.txt")
  end
  let(:wp_page) { Pages::FullWorkPackage.new(work_package, project) }

  def list_item(name)
    page.find("[data-test-selector='op-attachment-list-item']", text: name)
  end

  before do
    login_as user
    wp_page.visit_tab!("files")
  end

  it "shows image thumbnails, the exact upload time and the uploader" do
    within(list_item("image.png")) do
      expect(page).to have_css("img[data-test-selector='op-files-tab--file-list-item-thumbnail']" \
                               "[src$='/api/v3/attachments/#{image.id}/content']")
      expect(page).to have_test_selector("op-files-tab--file-list-item-timestamp", text: "2026-03-04 15:05")
      expect(page).to have_css(".op-file-list--item-avatar[title='Alice Example']")
    end

    within(list_item("notes.txt")) do
      expect(page).not_to have_test_selector("op-files-tab--file-list-item-thumbnail")
    end
  end

  it "keeps the upload time and the uploader visible next to the actions on hover" do
    item = list_item("image.png")
    item.hover

    expect(item).to have_selector(:button, accessible_name: I18n.t("js.label_remove_file", fileName: "image.png"))
    expect(item).to have_test_selector("op-files-tab--file-list-item-timestamp", text: "2026-03-04 15:05")
    expect(item).to have_css(".op-file-list--item-avatar", visible: :visible)
  end
end
