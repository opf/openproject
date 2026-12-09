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

RSpec.describe "work package list custom fields", :js do
  let(:user) { create(:admin) }
  let(:cf_page) { Pages::CustomFields::Index.new }
  let(:hierarchy_page) { Pages::CustomFields::Hierarchy.new }

  before do
    login_as user
  end

  describe "editing an existing list custom field" do
    let!(:custom_field) do
      create(
        :list_wp_custom_field,
        name: "Platform",
        possible_values: %w[Playstation Xbox Nintendo PC]
      )
    end

    before do
      cf_page.visit!
      click_on custom_field.name

      hierarchy_page.add_custom_field_state(custom_field)
      hierarchy_page.switch_tab "Values"
      hierarchy_page.expect_items("Playstation", "Xbox", "Nintendo", "PC")
    end

    it "adds new values" do
      hierarchy_page.add_items("Sega", "Atari")

      hierarchy_page.expect_items("Playstation", "Xbox", "Nintendo", "PC", "Sega", "Atari")
    end

    it "renames and reorders the values" do
      hierarchy_page.open_action_menu_for("Xbox")
      click_on "Edit"
      fill_in "Value label", with: "Sega", fill_options: { clear: :backspace }
      click_on "Save"
      expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: "Sega")

      hierarchy_page.open_action_menu_for("Playstation")
      click_on "Move to bottom"

      hierarchy_page.expect_items("Sega", "Nintendo", "PC", "Playstation")
      expect(custom_field.top_level_items.pluck(:label)).to eq(%w[Sega Nintendo PC Playstation])
    end

    it "sets a single default value" do
      hierarchy_page.open_action_menu_for("Xbox")
      click_on "Edit"
      check "Default"
      click_on "Save"
      expect(page).to have_test_selector("op-hierarchy-item--default", count: 1)

      hierarchy_page.open_action_menu_for("PC")
      click_on "Edit"
      check "Default"
      click_on "Save"

      expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: /PC.*Default/m)
      expect(page).to have_test_selector("op-hierarchy-item--default", count: 1)
      expect(custom_field.reload.default_value).to eq(custom_field.top_level_items.find_by!(label: "PC").id.to_s)
    end

    it "shows the correct breadcrumbs" do
      page.within_test_selector("custom-fields--page-header") do
        expect(page).to have_css(".breadcrumb-item", text: "Work packages")
        expect(page).to have_css(".breadcrumb-item", text: "Platform")
      end
    end

    context "with work packages using the values" do
      let(:xbox) { custom_field.top_level_items.find_by!(label: "Xbox") }

      before do
        create_list(:work_package_custom_value, 3, custom_field:, value: xbox.id)
      end

      it "deletes a value and all custom values using it" do
        hierarchy_page.open_action_menu_for("Xbox")
        click_on "Delete"
        check "I understand that this deletion cannot be reversed.", allow_label_click: true
        click_on "Delete permanently"

        hierarchy_page.expect_items("Playstation", "Nintendo", "PC")
        expect(CustomValue.where(custom_field:)).to be_empty
      end
    end
  end
end
