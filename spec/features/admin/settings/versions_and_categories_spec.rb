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

RSpec.describe "Versions and categories admin settings" do
  shared_let(:admin) { create(:admin) }

  before do
    login_as(admin)
  end

  def confirm_irreversible_action
    check "I understand that this action is not reversible"
    expect(page).to have_checked_field("I understand that this action is not reversible")
  end

  context "when the setting is off",
          with_flag: { work_package_multiple_categories: false },
          with_settings: { work_package_multiple_versions: false } do
    before do
      visit "/admin/settings/versions_and_categories"
    end

    it "shows the sidebar entry" do
      expect(page).to have_css("#menu-sidebar .op-menu--item-title", text: "Versions and categories")
    end

    it "shows the warning banner with a link to more information" do
      expect(page).to have_text(
        "There are important upcoming changes to versions and categories. Please carefully review the following settings."
      )
      expect(page).to have_link(
        "More information",
        href: OpenProject::Static::Links.url_for(:multiple_versions_documentation)
      )
      expect(page).to have_css(
        "a.Button--invisible[target='_blank'][rel='noopener']",
        text: "More information"
      )
    end

    it "shows the target versions and categories subheads" do
      expect(page).to have_css("h3", text: "Target versions")
      expect(page).to have_css("h3", text: "Categories")
      expect(page).to have_css("h4", text: "Action required")
    end

    it "shows the planned changes for target versions" do
      expect(page).to have_text("The “Version” field will be renamed “Target versions”.")
      within_test_selector("target-versions-section") do
        expect(page).to have_text(
          "This field is currently single-value. It will be converted to allow multiple values."
        )
      end
      expect(page).to have_text(
        "You can choose to manually run the conversion to enable multiple values before this automatic migration happens."
      )
    end

    it "shows the planned changes for categories" do
      within_test_selector("categories-section") do
        expect(page).to have_text("The “Category” field will be renamed “Categories”.")
        expect(page).to have_text(
          "This field is currently single-value. It will be converted to allow multiple values."
        )
        expect(page).to have_text(
          "You will be able to choose to enable multiple values before this automatic conversion happens."
        )
      end
    end

    it "shows the action required button" do
      expect(page).to have_link("Enable multiple values")
    end

    it "offers no enable button for categories" do
      within_test_selector("categories-section") do
        expect(page).to have_no_link("Enable multiple values")
      end
    end
  end

  context "when the setting is not writable",
          with_settings: { work_package_multiple_versions: false } do
    before do
      allow(Settings::Definition[:work_package_multiple_versions]).to receive(:writable?).and_return(false)
      visit "/admin/settings/versions_and_categories"
    end

    it "shows the not writable explanation instead of the enable button" do
      within_test_selector("target-versions-section") do
        expect(page).to have_no_link("Enable multiple values")
        expect(page).to have_text(
          "These settings are configured via environment variables. " \
          "If you would like to manually run the conversion to enable multiple values before the automatic migration, " \
          "update your configuration.yml file."
        )
      end
    end
  end

  context "when the setting is already on",
          with_settings: { work_package_multiple_versions: true } do
    before do
      visit "/admin/settings/versions_and_categories"
    end

    it "shows the recent changes notice with the documentation link" do
      expect(page).to have_css("h4", text: "Recent changes")
      expect(page).to have_text("The “Version” field has now been renamed “Target versions”.")
      expect(page).to have_text("The “Target versions” field now allows multiple values.")
      expect(page).to have_link(
        "our documentation",
        href: OpenProject::Static::Links.url_for(:multiple_versions_documentation)
      )
      within_test_selector("target-versions-section") do
        expect(page).to have_no_link("Enable multiple values")
      end
    end
  end

  context "when confirming the enable dialog", :js do
    before do
      Setting.work_package_multiple_versions = false

      visit "/admin/settings/versions_and_categories"
    end

    it "disables the confirm button until the checkbox is checked" do
      within_test_selector("target-versions-section") { click_on "Enable multiple values" }

      within "[role=alertdialog]" do
        expect(page).to have_button("Enable", disabled: true)

        confirm_irreversible_action

        expect(page).to have_button("Enable", disabled: false, wait: 10)
      end
    end

    it "flips the setting synchronously and shows the success state" do
      within_test_selector("target-versions-section") { click_on "Enable multiple values" }

      within_dialog "Enable multiple target versions" do
        confirm_irreversible_action
        expect(page).to have_button("Enable", disabled: false, wait: 10)
        click_button "Enable"
      end

      expect(page).to have_no_css("dialog")
      expect(page).to have_text("Recent changes", wait: 10)
      expect(page).to have_no_text("Enable multiple values")
      expect(Setting.find_by(name: "work_package_multiple_versions")).to have_attributes(value: true)
    end
  end

  context "when multiple categories is available", with_flag: { work_package_multiple_categories: true } do
    context "when both settings are on",
            with_settings: { work_package_multiple_versions: true, work_package_multiple_categories: true } do
      before do
        visit "/admin/settings/versions_and_categories"
      end

      it "shows only the merged recent changes" do
        expect(page).to have_heading("Recent changes", count: 1)
        expect(page).to have_text("The “Version” field has now been renamed “Target versions” and allows multiple values.")
        expect(page).to have_text("The “Category” field has now been renamed “Categories” and allows multiple values.")
        expect(page).to have_link(
          "our documentation",
          href: OpenProject::Static::Links.url_for(:versions_and_categories_documentation)
        )
        expect(page).to have_no_text("There are important upcoming changes")
        expect(page).to have_no_heading("Target versions")
        expect(page).to have_no_heading("Categories")
      end
    end

    context "when both settings are off" do
      before do
        Setting.work_package_multiple_versions = false
        Setting.work_package_multiple_categories = false

        visit "/admin/settings/versions_and_categories"
      end

      it "shows one combined action view" do
        within_test_selector("versions-and-categories") do
          expect(page).to have_heading("Planned changes in a future release", level: 2)
          expect(page).to have_heading("Action required", level: 2)
          expect(page).to have_no_heading("Target versions")
          expect(page).to have_no_heading("Categories")
          expect(page).to have_link("Enable multiple values", count: 1)
        end
      end

      it "merges into the recent changes after confirming the dialog", :js do
        click_on "Enable multiple values"

        within_dialog "Enable multiple values" do
          confirm_irreversible_action
          click_button "Enable"
        end

        within_test_selector("versions-and-categories") do
          expect(page).to have_no_link("Enable multiple values")
          expect(page).to have_heading("Recent changes")
        end
        expect(page).to have_no_dialog("Enable multiple values")
        expect(Setting.find_by(name: "work_package_multiple_versions")).to have_attributes(value: true)
        expect(Setting.find_by(name: "work_package_multiple_categories")).to have_attributes(value: true)
      end
    end

    context "when categories is off" do
      context "when target versions is on", with_settings: { work_package_multiple_versions: true } do
        before do
          visit "/admin/settings/versions_and_categories"
        end

        it "requires action in the categories section" do
          within_test_selector("categories-section") do
            expect(page).to have_css("h4", text: "Action required")
            expect(page).to have_link("Enable multiple values")
          end
        end

        it "keeps showing the recent changes for target versions" do
          within_test_selector("target-versions-section") do
            expect(page).to have_css("h4", text: "Recent changes")
            expect(page).to have_no_link("Enable multiple values")
          end
        end
      end

      context "when categories is not writable" do
        before do
          allow(Settings::Definition[:work_package_multiple_categories]).to receive(:writable?).and_return(false)
          visit "/admin/settings/versions_and_categories"
        end

        it "shows the not writable explanation instead of the enable button" do
          within_test_selector("categories-section") do
            expect(page).to have_no_link("Enable multiple values")
            expect(page).to have_text("These settings are configured via environment variables.")
          end
        end
      end

      context "when confirming the categories dialog", :js, with_settings: { work_package_multiple_versions: true } do
        before do
          visit "/admin/settings/versions_and_categories"

          within_test_selector("categories-section") { click_on "Enable multiple values" }
        end

        it "disables the confirm button until the checkbox is checked" do
          within_dialog "Enable multiple categories" do
            expect(page).to have_button("Enable", disabled: true)

            confirm_irreversible_action

            expect(page).to have_button("Enable", disabled: false)
          end
        end

        it "collapses the page into the merged recent changes" do
          within_dialog "Enable multiple categories" do
            confirm_irreversible_action
            click_button "Enable"
          end

          expect(page).to have_no_dialog("Enable multiple categories")
          within_test_selector("versions-and-categories") do
            expect(page).to have_heading("Recent changes")
            expect(page).to have_text("The “Category” field has now been renamed “Categories” and allows multiple values.")
            expect(page).to have_no_text("There are important upcoming changes")
            expect(page).to have_no_link("Enable multiple values")
          end
          expect(Setting.find_by(name: "work_package_multiple_categories")).to have_attributes(value: true)
        end
      end
    end
  end
end
