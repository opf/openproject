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
require "support/shared/embedded_keyboard_table_examples"

RSpec.describe "Work package table keyboard navigation", :js do
  let(:project) { create(:project) }
  let(:user) do
    create(:user,
           member_with_permissions: { project => %i[view_work_packages edit_work_packages add_work_packages] })
  end

  let!(:parent) { create(:work_package, project:, subject: "Charlie parent") }
  let!(:child) { create(:work_package, project:, parent:, subject: "Alpha child") }
  let!(:sibling) { create(:work_package, project:, subject: "Bravo sibling") }

  let(:wp_table) { Pages::WorkPackagesTable.new(project) }

  before do
    login_as(user)
    wp_table.visit!
    wp_table.expect_work_package_order(parent, child, sibling)
    wp_table.expect_inline_create_button
  end

  it "is one Tab stop and navigates by arrow keys" do
    wp_table.tab_into_table
    wp_table.expect_focus_on_row(parent)

    wp_table.press_keys(:down, :down, :right)
    wp_table.expect_focus_on_cell(sibling, :id)

    wp_table.press_keys(:right, :up, :up, :up)
    wp_table.expect_focus_on_column_header("Subject")

    wp_table.press_keys(:enter)
    within(:menu, "Subject") do
      expect(page).to have_selector(:role, "menuitemradio", focused: true)
    end
    wp_table.press_keys(:escape)
    expect(page).to have_no_menu
    wp_table.expect_focus_on_column_header("Subject")

    wp_table.press_keys(:down)
    wp_table.expect_focus_on_cell(parent, :subject)

    wp_table.press_keys(:up)
    wp_table.expect_focus_on_column_header("Subject")
    wp_table.press_keys(:enter)
    within(:menu, "Subject") do
      find(:role, "menuitemradio", text: "Sort ascending").click
    end
    expect(page).to have_selector(:columnheader, "Subject", aria: { sort: "ascending" })
    wp_table.expect_work_package_order(sibling, parent, child)
    wp_table.expect_focus_on_column_header("Subject")

    wp_table.press_keys(:down)
    wp_table.expect_focus_on_cell(sibling, :subject)

    wp_table.press_keys(%i[shift tab])
    wp_table.expect_focus_outside_table
  end

  it "toggles the column menu from its header and switches to a different header" do
    subject_header = find(:columnheader, "Subject")
    subject_header.click
    expect(page).to have_menu("Subject")
    subject_header.click
    expect(page).to have_no_menu

    subject_header.click
    find(:columnheader, "ID", exact: true).click
    expect(page).to have_menu("ID", exact: true)
    expect(page).to have_no_menu("Subject")
  end

  it "closes a column menu with Escape and keeps the header focused" do
    wp_table.tab_into_table
    wp_table.press_keys(:right, :right, :up)
    wp_table.expect_focus_on_column_header("Subject")

    wp_table.press_keys(:enter)
    expect(page).to have_selector(:role, "menuitemradio", focused: true)

    wp_table.press_keys(:escape)
    expect(page).to have_no_menu
    wp_table.expect_focus_on_column_header("Subject")
  end

  it "walks the row's controls with Tab and leaves after the last one" do
    wp_table.focus_row_by_keyboard(sibling)

    wp_table.press_keys(:tab)
    expect(page).to have_link(sibling.display_id.to_s, focused: true)
    wp_table.press_keys(:tab)
    wp_table.expect_focus_on_control(sibling, "Open details view")
    wp_table.press_keys(:tab)
    wp_table.expect_focus_on_control(sibling, "Open context menu")
    wp_table.press_keys(:tab)

    expect(page).to have_button("Create new work package", focused: true)

    wp_table.press_keys(%i[shift tab])
    wp_table.expect_focus_on_row(sibling)
  end

  it "walks back with Shift+Tab to the row and then leaves backwards" do
    wp_table.focus_row_by_keyboard(sibling)
    wp_table.press_keys(:tab, :tab, :tab)
    wp_table.expect_focus_on_control(sibling, "Open context menu")

    wp_table.press_keys(%i[shift tab])
    wp_table.expect_focus_on_control(sibling, "Open details view")
    wp_table.press_keys(%i[shift tab])
    expect(page).to have_link(sibling.display_id.to_s, focused: true)
    wp_table.press_keys(%i[shift tab])
    wp_table.expect_focus_on_row(sibling)
    wp_table.press_keys(%i[shift tab])
    wp_table.expect_focus_outside_table
  end

  it "selects only the row Enter is pressed on" do
    wp_table.focus_row_by_keyboard(parent)
    wp_table.press_keys(:enter)
    expect(page).to have_css("#{wp_table.row_selector(parent)}.-checked")

    wp_table.press_keys(:down, :enter)

    expect(page).to have_css("#{wp_table.row_selector(child)}.-checked")
    expect(page).to have_no_css("#{wp_table.row_selector(parent)}.-checked")
    expect(page).to have_css(".wp-table--row.-checked", count: 1)
  end

  it "returns focus to the cell when an inline editor is cancelled" do
    subject_field = wp_table.edit_field(sibling, :subject)
    subject_field.activate!
    subject_field.cancel_by_escape

    subject_field.expect_inactive!
    wp_table.expect_focus_on_cell(sibling, :subject)
  end

  it "saves a subject through the native keyboard editor and returns focus" do
    wp_table.focus_cell_by_keyboard(sibling, :subject)
    wp_table.press_keys(:enter)
    field = wp_table.edit_field(sibling, :subject)
    field.expect_active!
    field.input_element.set("Saved by native keyboard")
    wp_table.press_keys(:enter)

    field.expect_inactive!
    field.expect_display_value("Saved by native keyboard")
    wp_table.expect_focus_on_cell(sibling, :subject)
  end

  it "reaches a cell by keyboard" do
    wp_table.focus_cell_by_keyboard(child, :subject)
    wp_table.expect_focus_on_cell(child, :subject)
  end

  it "shows the row actions while the row or one of its cells has focus" do
    wp_table.focus_row_by_keyboard(child)
    expect(wp_table.table_container).to have_css("#{wp_table.row_selector(child)} .wp-table-context-menu-icon")
    expect(wp_table.table_container).to have_no_css("#{wp_table.row_selector(sibling)} .wp-table-context-menu-icon")

    wp_table.press_keys(:right)
    wp_table.expect_focus_on_cell(child, :id)
    expect(wp_table.table_container).to have_css("#{wp_table.row_selector(child)} .wp-table-context-menu-icon")
  end

  it "moves between rows with j and k from cell focus" do
    wp_table.focus_cell_by_keyboard(child, :subject)

    wp_table.press_keys("j")
    wp_table.expect_focus_on_row(sibling)

    wp_table.press_keys("k", "k")
    wp_table.expect_focus_on_row(parent)
  end

  it "jumps to the last row with End and to the header row with Home" do
    wp_table.focus_row_by_keyboard(child)

    wp_table.press_keys(:end)
    wp_table.expect_focus_on_row(sibling)

    wp_table.press_keys(:home)
    expect(wp_table.table_container).to have_css("thead tr", focused: true)
  end

  it "re-enters at the last focused cell when tabbing back into the table" do
    wp_table.focus_cell_by_keyboard(sibling, :subject)

    wp_table.press_keys(:tab)
    wp_table.expect_focus_on_control(sibling, "Open details view")
    wp_table.press_keys(:tab)
    wp_table.expect_focus_on_control(sibling, "Open context menu")
    wp_table.press_keys(:tab)
    expect(page).to have_button("Create new work package", focused: true)

    wp_table.press_keys(%i[shift tab])
    wp_table.expect_focus_on_cell(sibling, :subject)
  end

  it "opens the More actions menu from the keyboard and returns focus to its button on Escape" do
    find(:button, accessible_name: "More actions").send_keys(:enter)

    within(:menu, "More actions") do
      expect(page).to have_selector(:menuitem, "Configure view", focused: true)
    end

    wp_table.press_keys(:escape)
    expect(page).to have_no_menu
    expect(page).to have_button(accessible_name: "More actions", focused: true)
  end

  context "as a flat table" do
    let!(:query) do
      create(:query, user:, project:, column_names: %w[id subject],
                     sort_criteria: [%w[subject asc]], show_hierarchies: false)
    end

    before do
      wp_table.visit_query(query)
      wp_table.expect_work_package_order(child, sibling, parent)
      wp_table.expect_inline_create_button
    end

    it_behaves_like "an embedded keyboard table", drag_and_drop_enabled: true do
      let(:rows) { [child, sibling, parent] }
      let(:first_row_controls) { [child.display_id.to_s, "Open details view", "Open context menu"] }
      let(:next_control) { { role: :button, name: "Create new work package" } }
      let(:context_menu_enabled) { true }
      let(:axe_states) { [-> { wp_table.expect_focus_on_row(rows.first) }] }
    end
  end

  context "with more rows than fit the table" do
    let!(:tasks) do
      Array.new(17) { |index| create(:work_package, project:, subject: format("Task %02d", index + 1)) }
    end
    let!(:query) do
      create(:query, user:, project:, column_names: %w[id subject],
                     sort_criteria: [%w[subject asc]], show_hierarchies: false)
    end
    let(:original_window_size) { page.current_window.size }

    def fully_visible_row_ids
      page.evaluate_script(<<~JS)
        (() => {
          const container = document.querySelector('#content .work-package-table--container');
          const top = container.querySelector('thead tr').getBoundingClientRect().bottom;
          const bottom = container.getBoundingClientRect().top + container.clientTop + container.clientHeight;
          return Array.from(container.querySelectorAll('tbody tr[data-work-package-id]'))
            .filter((row) => {
              const rect = row.getBoundingClientRect();
              return rect.top >= top - 1 && rect.bottom <= bottom + 1;
            })
            .map((row) => row.dataset.workPackageId);
        })()
      JS
    end

    def table_order_ids
      [child, sibling, parent, *tasks].map { |work_package| work_package.id.to_s }
    end

    def focused_row_id
      page.evaluate_script("document.activeElement.closest('tr')?.dataset.workPackageId")
    end

    def page_down_keeping_last_row_in_view
      last_visible = fully_visible_row_ids.last
      wp_table.press_keys(:page_down)
      focused = focused_row_id

      aggregate_failures do
        expect(table_order_ids.index(focused)).to be >= table_order_ids.index(last_visible)
        expect(fully_visible_row_ids).to include(last_visible, focused)
      end
      focused
    end

    before do
      page.current_window.resize_to(original_window_size.first, 600)
      wp_table.visit_query(query)
      wp_table.expect_work_package_listed(tasks.last)
    end

    after do
      page.current_window.resize_to(*original_window_size)
    end

    it "pages without skipping rows and keeps the focused row clear of the sticky header" do
      wp_table.focus_row_by_keyboard(child)
      expect(fully_visible_row_ids.size).to be_between(3, table_order_ids.size - 1)

      first_landing = page_down_keeping_last_row_in_view
      second_landing = page_down_keeping_last_row_in_view
      expect(table_order_ids.index(second_landing)).to be > table_order_ids.index(first_landing)

      wp_table.press_keys(:page_up, :page_up)
      wp_table.expect_focus_on_row(child)
      expect(fully_visible_row_ids).to include(child.id.to_s)
    end

    it "scrolls back to the top when PageUp reaches the header row" do
      wp_table.focus_row_by_keyboard(child)
      wp_table.press_keys(:end)
      wp_table.expect_focus_on_row(tasks.last)
      expect(fully_visible_row_ids).not_to include(child.id.to_s)

      table_order_ids.size.times do
        break if page.has_css?("#content .work-package-table--container thead tr:focus", wait: 0)

        wp_table.press_keys(:page_up)
      end

      expect(wp_table.table_container).to have_css("thead tr", focused: true)
      expect(fully_visible_row_ids).to include(child.id.to_s)
    end
  end

  context "with a read-only column" do
    let!(:query) { create(:query, user:, project:, column_names: %w[id subject created_at]) }

    it "re-enters at a cell focused by pointer" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_listed(parent, child, sibling)

      wp_table.expect_inline_create_button

      wp_table.cell(sibling, :created_at).click
      wp_table.expect_focus_on_cell(sibling, :created_at)

      wp_table.press_keys(:tab)
      wp_table.expect_focus_on_control(sibling, "Open details view")
      wp_table.press_keys(:tab)
      wp_table.expect_focus_on_control(sibling, "Open context menu")
      wp_table.press_keys(:tab)
      expect(page).to have_button("Create new work package", focused: true)

      wp_table.press_keys(%i[shift tab])
      wp_table.expect_focus_on_cell(sibling, :created_at)
    end
  end

  context "in a grouped table" do
    let(:one) { create(:category, project:, name: "Group one") }
    let(:two) { create(:category, project:, name: "Group two") }
    let!(:parent) { create(:work_package, project:, category: one, subject: "Charlie parent") }
    let!(:child) { create(:work_package, project:, parent:, category: one, subject: "Alpha child") }
    let!(:sibling) { create(:work_package, project:, category: two, subject: "Bravo sibling") }
    let!(:query) do
      create(:query, user:, project:, column_names: %w[id subject],
                     sort_criteria: [%w[subject asc]], group_by: "category", show_hierarchies: false)
    end

    def expect_focus_on_group_header(name)
      expect(wp_table.table_container).to have_css("tr.wp-table--group-header", text: name, focused: true)
    end

    it "skips the rows of a collapsed group with j and k" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_order(child, parent, sibling)

      wp_table.focus_row_by_keyboard(child)
      wp_table.press_keys(:up, :left)
      expect(page).to have_no_css(wp_table.row_selector(child))
      expect_focus_on_group_header("Group one")

      wp_table.press_keys("j")
      expect_focus_on_group_header("Group two")

      wp_table.press_keys("k")
      expect_focus_on_group_header("Group one")
    end

    it "leaves natively from a group header without walking its expander" do
      wp_table.visit_query(query)
      wp_table.focus_row_by_keyboard(child)
      wp_table.press_keys(:up)
      expect_focus_on_group_header("Group one")

      wp_table.press_keys(:tab)

      wp_table.expect_focus_outside_table
    end

    it "toggles a group from its header cell with Enter and keeps the cell focused" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_order(child, parent, sibling)

      wp_table.focus_row_by_keyboard(child)
      wp_table.press_keys(:up, :right)
      expect(wp_table.table_container).to have_css("tr.wp-table--group-header > td", text: "Group one", focused: true)

      wp_table.press_keys(:enter)
      expect(page).to have_no_css(wp_table.row_selector(child))
      expect(wp_table.table_container).to have_css("tr.wp-table--group-header > td", text: "Group one", focused: true)

      wp_table.press_keys(:enter)
      expect(page).to have_css(wp_table.row_selector(child))
      expect(wp_table.table_container).to have_css("tr.wp-table--group-header > td", text: "Group one", focused: true)
    end

    it "collapses and expands a group from its header with Left, Right and Enter" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_order(child, parent, sibling)

      wp_table.focus_row_by_keyboard(child)
      wp_table.press_keys(:up)
      expect_focus_on_group_header("Group one")

      wp_table.press_keys(:left)
      expect(page).to have_no_css(wp_table.row_selector(child))
      expect_focus_on_group_header("Group one")

      wp_table.press_keys(:right)
      expect(page).to have_css(wp_table.row_selector(child))
      expect_focus_on_group_header("Group one")

      wp_table.press_keys(:enter)
      expect(page).to have_no_css(wp_table.row_selector(child))
      wp_table.press_keys(:enter)
      expect(page).to have_css(wp_table.row_selector(child))
      expect_focus_on_group_header("Group one")
    end
  end

  context "with an exclusion information icon" do
    let(:excluded_status) { create(:status, :excluded_from_totals) }
    let!(:excluded) do
      create(:work_package, project:, status: excluded_status, subject: "Delta excluded", estimated_hours: 8)
    end
    let!(:query) do
      create(:query, user:, project:, column_names: %w[id subject estimated_hours], display_sums: true)
    end

    it "walks a custom element's role button before leaving the grid" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_listed(excluded)
      wp_table.expect_inline_create_button
      expect(page).to have_css("opce-exclusion-info [tabindex]", visible: :all)

      wp_table.focus_row_by_keyboard(excluded)
      wp_table.press_keys(:tab)
      expect(page).to have_link(excluded.display_id.to_s, focused: true)
      wp_table.press_keys(:tab)
      expect(page).to have_button("Status excluded from hierarchy totals", focused: true)
      wp_table.press_keys(:tab)
      wp_table.expect_focus_on_control(excluded, "Open details view")
      wp_table.press_keys(:tab)
      wp_table.expect_focus_on_control(excluded, "Open context menu")
      wp_table.press_keys(:tab)

      expect(page).to have_button("Create new work package", focused: true)
    end

    it "jumps to the last totals cell with Ctrl+End from cell focus" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_order(excluded, sibling, child, parent)

      wp_table.focus_cell_by_keyboard(sibling, :subject)
      wp_table.press_keys(%i[control end])

      expect(wp_table.table_container)
        .to have_css("tbody:not(.work-package--results-tbody) > tr.wp-table--sums-row > td:last-child", focused: true)
    end

    it "moves down from the last row into the totals row" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_order(excluded, sibling, child, parent)

      wp_table.focus_cell_by_keyboard(parent, :estimated_time)
      wp_table.press_keys(:down)

      wp_table.expect_focus_on_totals_cell(:estimated_time)
    end
  end
end
