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

RSpec.describe "Watcher tab", :js do
  include Components::Autocompleter::NgSelectAutocompleteHelpers

  include_context "with axe on Cuprite"

  let!(:standard_global_role) { create(:empty_global_role) }
  let(:project) { create(:project) }
  let(:work_package) { create(:work_package, project:) }
  let(:tabs) { Components::WorkPackages::Tabs.new(work_package) }
  let(:role) { create(:project_role, permissions:) }
  let(:permissions) do
    %i(view_work_packages
       view_work_package_watchers
       delete_work_package_watchers
       add_work_package_watchers)
  end

  # Ensure users are eagerly created (and at top level). #58737 was caused by `other_user` not being there
  # in time for some cases => flaky user auto completer specs
  let!(:user) { create(:user, member_with_roles: { project => role }) }
  let!(:other_user) { create(:user, firstname: "Other", member_with_roles: { project => role }) }

  let(:watchers_tab) { find(".op-tab-row--link_selected", text: "WATCHERS") }

  def open_add_watcher_dialog
    return if page.has_css?(test_selector("op-watchers-add-autocompleter"), wait: 0)

    page.find_test_selector("op-add-watcher-dialog-trigger").click
  end

  def watcher_autocompleter
    open_add_watcher_dialog
    page.find_test_selector("op-watchers-add-autocompleter")
  end

  def select_watcher(target_user)
    autocomplete = watcher_autocompleter
    select_autocomplete autocomplete,
                        query: target_user.firstname,
                        select_text: target_user.name,
                        results_selector: "body"
  end

  def add_watcher(target_user)
    select_watcher(target_user)

    wait_for_turbo_stream { click_on "Add" }
  end

  def add_watchers(*target_users)
    target_users.each { |target_user| select_watcher(target_user) }

    wait_for_turbo_stream { click_on "Add" }
  end

  def remove_watcher(target_user)
    page.find_test_selector("op-watcher-row-#{target_user.id}-remove-button").click

    wait_for_network_idle if using_cuprite?
  end

  def toggle_watching(watched:)
    current_button = watched ? "#watch-button" : "#unwatch-button"
    expected_button = watched ? "#unwatch-button" : "#watch-button"
    find(current_button, wait: 20).click

    page.document.synchronize(30) do
      persisted = work_package.reload.watched_by?(user) == watched
      raise Capybara::ElementNotFound unless persisted && page.has_css?(expected_button, wait: 0)
    end
  end

  def expect_button_is_watching
    expect(page).to have_button("unwatch-button", accessible_name: "Unwatch work package", wait: 30)
    expect(page).to have_css("#unwatch-button .button--icon[eye-icon]")
  end

  def expect_button_is_not_watching
    expect(page).to have_button("watch-button", accessible_name: "Watch work package")
    expect(page).to have_css("#watch-button .button--icon[eye-closed-icon]")
  end

  shared_examples "watch and unwatch with button" do
    it "watching the WP modifies the watcher list" do
      # Expect WP watch button is in not-watched state
      expect_button_is_not_watching
      expect(page).not_to have_test_selector("op-watcher-row-#{user.id}")
      toggle_watching(watched: true)

      # Expect WP watch button causes watcher list to add user
      expect_button_is_watching
      expect(page).to have_test_selector("op-watcher-row-#{user.id}", count: 1, text: user.name)

      # Expect WP unwatch button causes watcher list to remove user
      toggle_watching(watched: false)
      expect_button_is_not_watching
      expect(page).not_to have_test_selector("op-watcher-row-#{user.id}")
    end
  end

  shared_examples "watchers tab" do
    before do
      login_as(user)
      wp_page.visit_tab! :watchers
      expect_angular_frontend_initialized
      wp_page.expect_tab "Watchers"
      wait_for_network_idle
    end

    it "modifying the watcher list modifies the watch button" do
      # Add user as watcher
      add_watcher(user)

      # Expect the addition of the user to toggle WP watch button
      expect(page).to have_test_selector("op-watcher-row-#{user.id}", count: 1, text: user.name)
      expect_button_is_watching

      # Expect watchers counter to increase
      tabs.expect_counter(watchers_tab, 1)
      expect(page).to be_axe_clean.within("[data-test-selector='op-watchers-list']")

      # Remove watcher from list
      remove_watcher(user)

      # Watchers counter should not be displayed
      tabs.expect_no_counter(watchers_tab)

      # Expect the removal of the user to toggle WP watch button
      expect(page).not_to have_test_selector("op-watcher-row-#{user.id}")
      expect_button_is_not_watching
    end

    it "adds multiple watchers in a single submission" do
      add_watchers(user, other_user)

      expect(page).to have_test_selector("op-watcher-row-#{user.id}", count: 1, text: user.name)
      expect(page).to have_test_selector("op-watcher-row-#{other_user.id}", count: 1, text: other_user.name)
      tabs.expect_counter(watchers_tab, 2)
    end

    context "with a user with arbitrary characters" do
      let!(:html_user) do
        create(:user,
               :skip_validations,
               firstname: "<em>foo</em>",
               member_with_roles: { project => role })
      end

      it "escapes the user name" do
        autocomplete = watcher_autocompleter
        target_dropdown = search_autocomplete autocomplete,
                                              query: "foo",
                                              results_selector: "body"

        expect(target_dropdown).to have_css(".ng-option", text: html_user.firstname)
        expect(target_dropdown).to have_no_css(".ng-option em")
      end
    end

    it "filters the results on the server as the query changes" do
      autocomplete = watcher_autocompleter
      target_dropdown = search_autocomplete autocomplete,
                                            query: other_user.firstname,
                                            results_selector: "body"

      expect(target_dropdown).to have_css(".ng-option", text: other_user.name)
      expect(target_dropdown).to have_no_css(".ng-option", text: user.name)
    end

    context "with all permissions" do
      it_behaves_like "watch and unwatch with button"
    end

    context "without watchers permission" do
      let(:permissions) { %i(view_work_packages view_work_package_watchers) }

      it_behaves_like "watch and unwatch with button"

      it "does not show the add watcher dialog trigger or remove buttons" do
        expect(page).to have_no_test_selector("op-add-watcher-dialog-trigger")

        toggle_watching(watched: true)

        expect(page).to have_test_selector("op-watcher-row-#{user.id}", text: user.name)
        expect(page).to have_no_test_selector("op-watcher-row-#{user.id}-remove-button")
      end
    end

    context "when auto completing users" do
      it "shows only the email address of the current user by default" do
        autocomplete = watcher_autocompleter
        target_dropdown = search_autocomplete autocomplete,
                                              query: "",
                                              results_selector: "body"

        # Your own mail address is visible
        expect(target_dropdown).to have_css(".ng-option", text: user.name)
        expect(target_dropdown).to have_css(".ng-option", text: user.mail)

        # Other users addresses are invisible
        expect(target_dropdown).to have_css(".ng-option", text: other_user.name)
        expect(target_dropdown).to have_no_css(".ng-option", text: other_user.mail)
      end

      context "with view_user_email permissions" do
        let!(:standard_global_role) { create(:standard_global_role) }

        it "shows the email address of all users" do
          autocomplete = watcher_autocompleter
          target_dropdown = search_autocomplete autocomplete,
                                                query: "",
                                                results_selector: "body"

          # Your own mail address is visible
          expect(target_dropdown).to have_css(".ng-option", text: user.name)
          expect(target_dropdown).to have_css(".ng-option", text: user.mail)

          # Other users addresses are visible as well
          expect(target_dropdown).to have_css(".ng-option", text: other_user.name)
          expect(target_dropdown).to have_css(".ng-option", text: other_user.mail)
        end
      end
    end
  end

  context "within a primerized split screen" do
    let(:wp_page) { Pages::PrimerizedSplitWorkPackage.new(work_package) }
    let(:tabs) { Components::WorkPackages::PrimerizedTabs.new }
    let(:watchers_tab) { "watchers" }

    it_behaves_like "watchers tab"

    context "without view_work_package_watchers permission" do
      let(:permissions) { %i(view_work_packages) }

      before do
        login_as(user)
        wp_page.visit_tab! :watchers
        expect_angular_frontend_initialized
        wp_page.expect_tab "Watchers"
        wait_for_network_idle
      end

      it "shows an error state instead of the watcher list" do
        expect(page).to have_test_selector("watchers-error-blankslate")
        expect(page).to have_text(I18n.t("work_package_watchers_tab.empty_state.not_allowed"))
      end
    end
  end

  context "within a full screen" do
    let(:wp_page) { Pages::FullWorkPackage.new(work_package) }

    it_behaves_like "watchers tab"
  end

  context "when the work package has a watcher" do
    let(:watchers) { create(:watcher, watchable: work_package, user:) }
    let(:wp_table) { Pages::WorkPackagesTable.new(project) }

    before do
      watchers
      login_as(user)
      wp_table.visit!
      wp_table.expect_work_package_listed work_package
    end

    it "shows the number of watchers [#33685]" do
      wp_table.open_full_screen_by_doubleclick(work_package)
      expect(page).to have_test_selector("tab-count", text: "(1)")
    end
  end

  context "with a placeholder user in the project" do
    let!(:placeholder) { create(:placeholder_user, name: "PLACEHOLDER") }
    let(:wp_page) { Pages::FullWorkPackage.new(work_package) }

    before do
      login_as(user)
      wp_page.visit_tab! :watchers
      wait_for_network_idle
    end

    it "does not show the placeholder user as an option" do
      autocomplete = watcher_autocompleter
      target_dropdown = search_autocomplete autocomplete,
                                            query: "",
                                            results_selector: "body"

      expect(target_dropdown).to have_css(".ng-option", text: user.name)
      expect(target_dropdown).to have_no_css(".ng-option", text: placeholder.name)
    end
  end
end
