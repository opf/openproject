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

module Pages
  class Calendar < ::Pages::Page
    include ::Components::Autocompleter::NgSelectAutocompleteHelpers

    attr_reader :project,
                :filters,
                :query

    def initialize(project, query = nil)
      super()

      @project = project
      @filters = ::Components::WorkPackages::Filters.new
      @query = query
    end

    def path
      project_calendar_path(project, id: query&.id || "new")
    end

    def add_item(start_date, end_date)
      page.document.synchronize do
        drag_n_drop_element(from: date_container(start_date), to: date_container(end_date))
      end

      ::Pages::PrimerizedSplitWorkPackage.new project:
    end

    def resize_start_date(work_package, date)
      resize_date(work_package, date, end_date: false)
    end

    def resize_end_date(work_package, date)
      resize_date(work_package, date, end_date: true)
    end

    def resize_date(work_package, date, end_date: true)
      selector = end_date ? ".fc-event-resizer-end" : ".fc-event-resizer-start"

      page.document.synchronize do
        wp_strip = event(work_package)

        page
          .driver
          .browser
          .action
          .move_to(wp_strip.native)
          .perform

        resizer = event(work_package).find(selector, visible: :visible)
        raise Capybara::ElementNotFound if resizer.native.rect.width.zero?

        drag_n_drop_element(from: resizer, to: date_container(date))
      end
    end

    def drag_event(work_package, target)
      page.document.synchronize do
        drag_n_drop_element(from: event(work_package), to: date_container(target))
      end
      expect_and_dismiss_toaster(message: I18n.t("js.notice_successful_update"))
    end

    def date_container(date)
      str = date.respond_to?(:iso8601) ? date.iso8601 : date.to_s
      page.find(".fc-day[data-date='#{str}'] .fc-daygrid-day-frame")
    end

    def expect_title(title = "Unnamed calendar")
      expect(page).to have_css ".editable-toolbar-title--fixed", text: title
    end

    def expect_event(work_package, present: true)
      expect(page).to have_conditional_selector(present, ".fc-event", text: work_package.subject, wait: 10)
    end

    def open_split_view(work_package)
      page
        .find(".fc-event", text: work_package.subject)
        .click

      ::Pages::PrimerizedSplitWorkPackage.new(work_package, project)
    end

    def event(work_package)
      page.find(".fc-event", text: work_package.subject)
    end

    def expect_wp_not_resizable(work_package)
      expect(page).to have_css(".fc-event:not(.fc-event-resizable)", text: work_package.subject)
    end

    def expect_wp_not_draggable(work_package)
      expect(page).to have_css(".fc-event:not(.fc-event-draggable)", text: work_package.subject)
    end

    def set_title(title)
      fill_in "Title", with: title
    end

    def set_project(project)
      select_autocomplete(find('[data-test-selector="project_id"]'),
                          query: project,
                          results_selector: "body",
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

    def click_on_create_button
      page.find_test_selector("add-calendar-button").click
    end

    def click_on_cancel_button
      click_on "Cancel"
    end

    def expect_create_button
      expect(page).to have_test_selector "add-calendar-button"
    end

    def expect_no_create_button
      expect(page).not_to have_test_selector "add-calendar-button"
    end

    def expect_delete_button(query)
      expect(page).to have_test_selector "calendar-remove-#{query.id}"
      expect(page).to have_link(accessible_name: "Delete #{query.name}", exact: true)
    end

    def expect_no_delete_button(query)
      expect(page).not_to have_test_selector "calendar-remove-#{query.id}"
    end

    def expect_no_views_visible
      expect(page).to have_text "There is currently nothing to display."
    end

    def expect_view_visible(query)
      expect(page).to have_css "td", text: query.name
    end

    def expect_view_not_visible(query)
      expect(page).to have_no_css "td", text: query.name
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
  end
end
