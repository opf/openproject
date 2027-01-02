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

require "support/pages/page"
require "support/pages/work_packages/work_package_cards"

module Pages
  class TeamPlanner < ::Pages::WorkPackageCards
    include ::Components::Autocompleter::NgSelectAutocompleteHelpers

    attr_reader :filters

    def initialize(project)
      super

      @filters = ::Components::WorkPackages::Filters.new
    end

    def path
      new_project_team_planners_path(project)
    end

    def expect_title(title = "Unnamed team planner")
      expect(page).to have_css(".editable-toolbar-title--input") { |node| node.value == title }
    end

    def save_as(name)
      click_setting_item "Save as"

      fill_in "save-query-name", with: name

      click_button "Save"

      expect_toast message: "Successful creation."
      expect_title name
    end

    def click_setting_item(label)
      ::Components::WorkPackages::SettingsMenu
        .new.open_and_choose(label)
    end

    def expect_empty_state(present: true)
      expect(page).to have_conditional_selector(present,
                                                ".op-team-planner--no-data",
                                                text: "Add assignees to set up your team planner.")
    end

    def expect_view_mode(text)
      expect(page).to have_css('[data-test-selector="op-team-planner--view-select-dropdown"]', text:)

      param = {
        "Work week" => :resourceTimelineWorkWeek,
        "1-week" => :resourceTimelineWeek,
        "2-week" => :resourceTimelineTwoWeeks
      }[text]

      expect(page).to have_current_query_params(a_hash_including("cview" => param.to_s))
    end

    def switch_view_mode(text)
      expect(page).to have_no_css("#op-team-planner--view-select-dropdown")
      find('[data-test-selector="op-team-planner--view-select-dropdown"]').click
      find("#op-team-planner--view-select-dropdown .menu-item", exact_text: text).click

      expect_view_mode(text)
    end

    def expect_assignee(user, present: true)
      name = user.is_a?(User) ? user.name : user.to_s
      expect(page).to have_conditional_selector(present, ".fc-resource", text: name, wait: 10)
    end

    def add_item(assignee, start_date, end_date)
      script = <<~JS
        var event = new CustomEvent(
          'teamPlannerSelectDate',
          {
            detail: {
              assignee: arguments[0],
              start: arguments[1],
              end: arguments[2]
            }
          });

        document.dispatchEvent(event);
      JS

      page.execute_script(script, assignee, start_date, end_date)
      ::Pages::SplitWorkPackageCreate.new project:
    end

    def remove_assignee(user)
      page.find(%([data-qa-remove-assignee="#{user.id}"])).click
    end

    def within_lane(user, &)
      raise ArgumentError.new("Expected instance of principal") unless user.is_a?(Principal)

      page.within(lane(user), &)
    end

    def expect_event(work_package, present: true)
      if present
        expect(page).to have_css(".fc-event", text: work_package.subject, wait: 10)
      else
        expect(page).to have_no_css(".fc-event", text: work_package.subject)
      end
    end

    def expect_resizable(work_package, resizable: true)
      if resizable
        expect(page).to have_css(".fc-event.fc-event-resizable", text: work_package.subject, wait: 10)
      else
        expect(page).to have_css(".fc-event:not(.fc-event-resizable)", text: work_package.subject, wait: 10)
      end
    end

    def expect_no_views_rendered
      expect(page).to have_text "There is currently nothing to display."
    end

    def expect_views_rendered(*queries)
      rendered_query_names = all("td.name").map(&:text)

      expect(rendered_query_names).to match_array(queries.map(&:name))
    end

    def expect_delete_buttons_for(*queries)
      within "#content-wrapper" do
        queries.each do |query|
          expect(page).to have_css "[data-test-selector='team-planner-remove-#{query.id}']"
          expect(page).to have_link(accessible_name: "Delete #{query.name}", exact: true)
        end
      end
    end

    def expect_no_delete_buttons_for(*queries)
      queries.each do |query|
        expect(page).to have_no_css "[data-test-selector='team-planner-remove-#{query.id}']"
      end
    end

    def expect_view_not_rendered(query)
      expect(page).to have_no_css "td", text: query.name
    end

    def expect_create_button
      expect(page).to have_test_selector "add-team-planner-button"
    end

    def expect_no_create_button
      expect(page).not_to have_test_selector "add-team-planner-button"
    end

    def expect_views_listed_in_order(*queries)
      expected_names = queries.map(&:name)

      # Sorting reloads the whole page (the sort links navigate via a full
      # browser visit, not a Turbo Stream), so the rows are replaced
      # asynchronously. Asserting against a one-shot snapshot of the rows races
      # the reload and intermittently reads the previous order. Use retrying
      # matchers that re-query the document until the new order settles.
      within ".generic-table tbody" do
        expect(page).to have_css("tr td.name", count: expected_names.size)
        expected_names.each_with_index do |name, index|
          expect(page).to have_css("tr:nth-of-type(#{index + 1}) td.name", exact_text: name)
        end
      end
    end

    def click_to_sort_by(header_name)
      old_href = page.find(".generic-table thead").find_link(header_name)["href"]
      super

      page.document.synchronize(20) do
        new_href = page.find(".generic-table thead", wait: 0).find_link(header_name, wait: 0)["href"]
        raise Capybara::ElementNotFound if new_href == old_href
      end
    end

    def click_on_create_button
      page.find_test_selector("add-team-planner-button").click
    end

    def click_on_cancel_button
      click_on "Cancel"
    end

    def set_title(title)
      fill_in "Title", with: title
    end

    def set_project(project)
      select_autocomplete(find('[data-test-selector="project_id"]'),
                          query: project,
                          results_selector: "body",
                          wait_dropdown_open: true,
                          wait_for_fetched_options: false)
    end

    # Types +query+ into the project autocompleter without selecting anything
    # and returns the open dropdown, so that its options can be tested.
    def search_project(query)
      search_autocomplete(find('[data-test-selector="project_id"]'),
                          query:,
                          results_selector: "body",
                          wait_for_fetched_options: false)
    end

    def set_public
      check "Public"
    end

    def set_favoured
      check "Favorite"
    end

    def click_on_submit
      click_on "Create"
    end

    def add_assignee(name)
      return if page.has_selector?(".fc-resource", text: name, wait: 0)

      return if click_add_user(already_added: name) == :already_added

      select_user_to_add(name)
      expect_and_dismiss_toaster
    end

    def search_assignee(name)
      click_add_user
      search_autocomplete -> { page.find('[data-test-selector="tp-add-assignee"]') },
                          query: name,
                          results_selector: "body"
    end

    def click_add_user(already_added: nil)
      wait_for_loaded
      autocomplete = -> { page.find('[data-test-selector="tp-add-assignee"]') }
      input_selector = '[data-test-selector="tp-add-assignee"] input'
      button_selector = [
        '[data-test-selector="tp-assignee-add-button"]',
        '[data-test-selector="op-team-planner--empty-state-button"]'
      ].join(", ")
      panel_selector = "body .ng-dropdown-panel"
      ready_selector = [input_selector, button_selector].join(", ")

      wait_for_add_user_controls(ready_selector, already_added)
      return :already_added if assignee_present?(already_added)

      open_add_user_input(input_selector, button_selector, already_added)
      return :already_added if assignee_present?(already_added)

      ng_click_autocompleter(autocomplete) unless page.has_selector?(panel_selector, wait: 0)
      ng_find_dropdown(autocomplete, results_selector: "body")
      :opened
    end

    def wait_for_add_user_controls(ready_selector, already_added)
      page.document.synchronize(30) do
        raise Capybara::ElementNotFound unless assignee_present?(already_added) || page.has_css?(ready_selector, wait: 0)
      end
    rescue Capybara::ElementNotFound
      reload!
      wait_for_loaded
      page.document.synchronize(30) do
        raise Capybara::ElementNotFound unless assignee_present?(already_added) || page.has_css?(ready_selector, wait: 0)
      end
    end

    def open_add_user_input(input_selector, button_selector, already_added, retry_after_reload: true)
      return if assignee_present?(already_added) || page.has_selector?(input_selector, wait: 0)

      page.first(button_selector, minimum: 1, wait: 20).click

      page.document.synchronize(30) do
        raise Capybara::ElementNotFound unless assignee_present?(already_added) || page.has_selector?(input_selector, wait: 0)
      end
    rescue Capybara::ElementNotFound
      raise unless retry_after_reload

      reload!
      wait_for_loaded
      wait_for_add_user_controls([input_selector, button_selector].join(", "), already_added)
      open_add_user_input(input_selector, button_selector, already_added, retry_after_reload: false)
    end

    def assignee_present?(name)
      name && page.evaluate_script(<<~JS, name)
        Array.from(document.querySelectorAll(".fc-resource"))
          .some((element) => element.textContent.includes(arguments[0]))
      JS
    end

    def select_user_to_add(name)
      select_autocomplete -> { page.find('[data-test-selector="tp-add-assignee"]') },
                          query: name,
                          wait_dropdown_open: false,
                          results_selector: "body"
    end

    def expect_user_selectable(user, present: true)
      name = user.is_a?(User) ? user.name : user.to_s

      expect(page).to have_conditional_selector(present,
                                                "body .ng-dropdown-panel .ng-option",
                                                text: name)
    end

    def change_wp_date_by_resizing(work_package, number_of_days:, is_start_date:)
      date_attribute = is_start_date ? :start_date : :due_date
      expected_date = work_package.reload.public_send(date_attribute) + number_of_days.days
      changed = false

      3.times do |attempt|
        wp_strip = event(work_package)

        page
          .driver
          .browser
          .action
          .move_to(wp_strip.native)
          .pause(duration: 0.5)
          .perform

        resizer_selector = is_start_date ? ".fc-event-resizer-start" : ".fc-event-resizer-end"
        resizer = wp_strip.find(resizer_selector)
        drag_by_pixel(element: resizer, by_x: number_of_days * 250, by_y: 0)

        changed = work_package_date_changed?(work_package, date_attribute, expected_date)
        break if changed
        break if attempt == 2

        reload!
        wait_for_loaded
      end

      raise Capybara::ElementNotFound, "Work package date did not change after resizing" unless changed
    end

    def work_package_date_changed?(work_package, date_attribute, expected_date)
      page.document.synchronize(20) do
        raise Capybara::ElementNotFound unless work_package.reload.public_send(date_attribute) == expected_date
      end

      true
    rescue Capybara::ElementNotFound
      false
    end

    def drag_wp_by_pixel(work_package, by_x, by_y)
      source = event(work_package)

      drag_by_pixel(element: source, by_x:, by_y:)
    end

    def drag_wp_to_lane(work_package, user)
      wp_strip = event(work_package)
      lane = lane(user)

      drag_by_pixel(element: wp_strip, by_x: 0, by_y: y_distance(from: wp_strip, destination: lane))
    end

    def drag_to_remove_dropzone(work_package, expect_removable: true)
      retry_block do
        source = event(work_package)
        start_dragging(source)
      end

      # Move the footer first to signal we're dragging something
      footer = find('[data-test-selector="op-team-planner-footer"]')
      drag_element_to(footer)

      dropzone = find('[data-test-selector="op-team-planner-dropzone"]', wait: 10)
      drag_element_to(dropzone)

      if expect_removable
        expect(page).to have_css("span", text: I18n.t("js.team_planner.drag_here_to_remove"))
      else
        expect(page).to have_css("span", text: I18n.t("js.team_planner.cannot_drag_here"))
      end

      drag_release
      expect(page).to have_no_css('[data-test-selector="op-team-planner-dropzone"]')

      if expect_removable
        expect_and_dismiss_toaster(message: "Successful update.")
      else
        expect_no_toaster
      end

      expect_event(work_package, present: !expect_removable)
    end

    def event(work_package)
      page.find(".fc-event", text: work_package.subject)
    end

    def lane(user)
      type = ::API::V3::Principals::PrincipalType.for(user)
      href = ::API::V3::Utilities::PathHelper::ApiV3Path.send(type, user.id)

      page.find(%(.fc-timeline-lane[data-resource-id="#{href}"]), wait: 20)
    end

    def expect_wp_not_resizable(work_package)
      expect(page).to have_css(".fc-event:not(.fc-event-resizable)", text: work_package.subject)
    end

    def expect_wp_not_draggable(work_package)
      expect(page).to have_css(".fc-event:not(.fc-event-draggable)", text: work_package.subject)
    end

    def expect_no_menu_item(name)
      within(:navigation, I18n.t(:label_main_menu)) do
        expect(page).to have_no_link(name)
      end
    end

    def y_distance(from:, destination:)
      y_center(destination) - y_center(from)
    end

    def y_center(element)
      element.native.location.y + (element.native.size.height / 2)
    end

    def wait_for_loaded
      expect(page).to have_css('[data-test-selector="op-team-planner--calendar-pane"] full-calendar')
      expect(page).to have_no_css(".op-team-planner--wp-loading-skeleton", wait: 10)
    end
  end
end
