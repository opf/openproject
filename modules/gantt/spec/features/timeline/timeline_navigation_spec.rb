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

RSpec.describe "Work package timeline navigation",
               :js do
  include_context "with axe on Cuprite"

  let(:user) { create(:admin) }
  let(:enabled_module_names) { %i[work_package_tracking gantt] }
  let(:project) { create(:project, enabled_module_names:) }
  let(:query_menu) { Components::Submenu.new }
  let(:wp_timeline) { Pages::WorkPackagesTimeline.new(project) }
  let(:wp_table) { Pages::WorkPackagesTable.new(project) }
  let(:settings_menu) { Components::WorkPackages::SettingsMenu.new }
  let(:group_by) { Components::WorkPackages::GroupBy.new }
  let(:context_menu) { Components::WorkPackages::ContextMenu.new }
  let(:milestone_type) { create(:type, is_milestone: true) }

  let(:work_package) do
    create(:work_package,
           project:,
           start_date: Date.current,
           due_date: Date.current + 5.days)
  end

  let!(:query) do
    query = build(:query_with_view_gantt, user:, project:)
    query.timeline_visible = true

    query.save!
    query
  end

  before do
    work_package
    login_as(user)
  end

  describe "with multiple queries" do
    let(:type) { create(:type) }
    let(:type2) { create(:type) }
    let(:project) { create(:project, enabled_module_names:, types: [type, type2]) }

    let!(:work_package) do
      create(:work_package,
             project:,
             type:)
    end

    let!(:work_package2) do
      create(:work_package,
             project:,
             type: type2)
    end

    let!(:query) do
      query = build(:query_with_view_work_packages_table, user:, project:)
      query.column_names = ["id", "type", "subject"]
      query.filters.clear
      query.timeline_visible = false
      query.add_filter("type_id", "=", [type.id])
      query.name = "Query without Timeline"

      query.save!
      create(:view_work_packages_table,
             query:)

      query
    end

    let!(:query_tl) do
      query = build(:query_with_view_gantt, user:, project:)
      query.column_names = ["id", "type", "subject"]
      query.filters.clear
      query.add_filter("type_id", "=", [type2.id])
      query.timeline_visible = true
      query.name = "Query with Timeline"

      query.save!
      create(:view_gantt,
             query:)

      query
    end

    it "can move from and to the timeline query (Regression test #26086)" do
      # Visit timeline query
      wp_timeline.visit_query query_tl

      expect(wp_timeline).to have_test_selector("op-breadcrumbs--item", text: "Gantt charts")
      expect(wp_timeline).to have_css(".op-breadcrumbs--current", text: "Query with Timeline", aria: { current: "page" })

      wp_timeline.expect_timeline!(open: true)
      wp_timeline.expect_work_package_listed work_package2
      wp_timeline.ensure_work_package_not_listed! work_package

      # Navigate to the WP module
      find(:button, accessible_name: "Go back one menu level").click
      find(:button, accessible_name: "Open Work packages sub-menu").click

      # Select other query
      query_menu.search_for_item query.name
      query_menu.expect_item query.name
      query_menu.click_item query.name
      wp_timeline.expect_timeline!(open: false)
      wp_table.expect_work_package_listed work_package
      wp_table.ensure_work_package_not_listed! work_package2

      # Navigate to the Gantt module again
      find(:button, accessible_name: "Go back one menu level").click
      find(:button, accessible_name: "Open Gantt charts sub-menu").click

      # Select first query again
      query_menu.click_item query_tl.name

      wp_timeline.expect_timeline!(open: true)
      wp_timeline.expect_work_package_listed work_package2
      wp_timeline.ensure_work_package_not_listed! work_package

      # The timeline rendered after navigating back still responds
      find(".wp-row-#{work_package2.id}-timeline").right_click
      context_menu.expect_options "Add predecessor"
    end

    it "can open a context menu in the timeline (Regression #30761)" do
      # Visit timeline query
      wp_timeline.visit_query query_tl

      wp_timeline.expect_timeline!(open: true)
      wp_timeline.expect_work_package_listed work_package2
      wp_timeline.ensure_work_package_not_listed! work_package

      retry_block do
        context_menu.close_if_open
        find(".wp-row-#{work_package2.id}-timeline").right_click
        context_menu.expect_options "Add predecessor", "Add successor"
      end
    end
  end

  describe "with the default query" do
    let(:closed_status) { create(:closed_status, name: "Closed") }
    let(:project) { create(:project, types: [milestone_type], enabled_module_names:) }

    let!(:wp_milestone) do
      create(:work_package,
             project:,
             type: milestone_type)
    end
    let!(:wp_closed) do
      create(:work_package,
             project:,
             status: closed_status)
    end

    it "shows the timeline open initially" do
      wp_timeline.visit!
      loading_indicator_saveguard

      # The timeline is open per default
      wp_timeline.expect_timeline!(open: true)

      # Further, there is an active filter on open work packages
      wp_timeline.expect_work_package_listed(wp_milestone)
      wp_timeline.expect_work_package_listed(work_package)
      wp_timeline.expect_work_package_not_listed(wp_closed)
    end
  end

  it "can save the open state and zoom of timeline" do
    wp_timeline.visit_query query
    wp_timeline.expect_work_package_listed(work_package)

    # Should be initially open
    wp_timeline.expect_timeline!(open: true)

    # Should have an active element rendered
    wp_timeline.expect_timeline_element(work_package)

    # Expect zoom out from auto to days
    wp_timeline.expect_zoom_at :auto

    # Zooming in = days
    expect(page).to have_css("#work-packages-timeline-zoom-in-button[aria-disabled='true']")
    expect(page).to be_axe_clean.within("#work-packages-timeline-mode-selection")
    wp_timeline.zoom_in
    wp_timeline.expect_zoom_at :auto
    wp_timeline.zoom_out
    wp_timeline.expect_zoom_at :weeks

    # Save the query
    settings_menu.open_and_save_query_as "foobar"
    wp_timeline.expect_title "foobar"

    # Check the query
    query = Query.last
    expect(query.timeline_visible).to be_truthy
    expect(query.timeline_zoom_level).to eq "weeks"

    # Revisit page
    wp_timeline.visit_query query
    wp_timeline.expect_work_package_listed(work_package)
    wp_timeline.expect_timeline!(open: true)
    wp_timeline.expect_timeline_element(work_package)

    # Expect zoom at weeks
    wp_timeline.expect_zoom_at :weeks

    # Go back to autozoom
    wp_timeline.autozoom
    wp_timeline.expect_zoom_at :auto

    # Save
    wp_timeline.save
    wp_timeline.expect_and_dismiss_toaster message: "Successful update"

    query.reload
    expect(query.timeline_zoom_level).to eq "auto"
  end

  describe "with a hierarchy being shown" do
    let!(:child_work_package) do
      create(:work_package,
             project:,
             parent: work_package,
             start_date: Date.current,
             due_date: Date.current + 5.days)
    end
    let(:hierarchy) { Components::WorkPackages::Hierarchies.new }

    let!(:query) do
      query = build(:query_with_view_gantt, user:, project:)
      query.show_hierarchies = true
      query.timeline_visible = true

      query.save!
      query
    end

    it "toggles the hierarchy in both views" do
      wp_timeline.visit_query query
      loading_indicator_saveguard
      wp_timeline.expect_work_package_listed(work_package)
      wp_timeline.expect_work_package_listed(child_work_package)

      # Should be initially opened
      wp_timeline.expect_timeline!(open: true)

      # Should have an active element rendered
      wp_timeline.expect_timeline_element(work_package)
      wp_timeline.expect_timeline_element(child_work_package)

      # Hierarchy mode is enabled by default
      hierarchy.expect_hierarchy_at(work_package)
      hierarchy.expect_leaf_at(child_work_package)

      hierarchy.toggle_row(work_package)
      hierarchy.expect_hidden(child_work_package)
      wp_timeline.expect_hidden_row(child_work_package)
    end
  end

  describe "when table is grouped" do
    let(:project) { create(:project) }
    let(:category) { create(:category, project:, name: "Foo") }
    let(:category2) { create(:category, project:, name: "Bar") }
    let(:wp_table) { Pages::WorkPackagesTable.new(project) }
    let(:relations) { Components::WorkPackages::Relations.new(wp_cat1) }

    let!(:wp_cat1) do
      create(:work_package,
             project:,
             category:,
             start_date: Date.current,
             due_date: Date.current + 5.days)
    end
    let!(:wp_cat2) do
      create(:work_package,
             project:,
             category: category2,
             start_date: Date.current + 5.days,
             due_date: Date.current + 10.days)
    end

    let!(:milestone_work_package) do
      create(:work_package,
             project:,
             type: milestone_type,
             start_date: Date.current - 10.days,
             due_date: Date.current - 10.days,
             subject: "My milestone")
    end

    let!(:wp_none) do
      create(:work_package,
             project:)
    end

    let!(:relation) do
      create(:relation,
             from: wp_cat1,
             to: wp_cat2,
             relation_type: Relation::TYPE_FOLLOWS)
    end

    let!(:query) do
      query = build(:query_with_view_gantt, user:, project:)
      query.column_names = ["id", "subject", "category"]
      query.show_hierarchies = false
      query.timeline_visible = true

      query.save!
      query
    end

    it "mirrors group handling when grouping by category" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_listed(wp_cat1, wp_cat2, wp_none)

      group_by.enable_via_menu "Category"

      # Expect table to be grouped as WP created above
      expect(page).to have_css(".group--value .count", count: 3)

      # Expect timeline to have relation between first and second group
      wp_timeline.expect_timeline_relation(wp_cat1, wp_cat2)

      # Collapse Foo section
      header = find(".wp-table--group-header", text: "Foo (1)")
      header.find(".expander").click
      wp_timeline.ensure_work_package_not_listed!(wp_cat1)

      # Relation should be hidden
      wp_timeline.expect_no_timeline_relation(wp_cat1, wp_cat2)
    end

    it "removes the relation element when removed in split screen" do
      wp_table.visit_query(query)
      wp_table.expect_work_package_listed(wp_cat1, wp_cat2, wp_none)

      # Expect timeline to have relation between first and second group
      within(".work-packages-split-view--tabletimeline-side") do
        wp_timeline.expect_timeline_relation(wp_cat1, wp_cat2)
        wp_timeline.expect_timeline_element(wp_cat1)
        wp_timeline.expect_timeline_element(wp_cat2)
      end

      split_view = wp_table.open_split_view(wp_cat1)
      split_view.switch_to_tab tab: :relations

      relations.remove_relation(relation)

      # Relation should be removed in TL
      within(".work-packages-split-view--tabletimeline-side") do
        wp_timeline.expect_timeline_element(wp_cat1)
        wp_timeline.expect_timeline_element(wp_cat2)
        wp_timeline.expect_no_timeline_relation(wp_cat1, wp_cat2)
      end
    end

    it "shows milestone icons on collapsed project group rows but not on expanded ones" do
      wp_table.visit_query(query)

      # The button to fold/expand all groups is only present when grouping
      expect(page)
        .to have_no_button(accessible_name: "Collapse or expand groups", exact: true)

      group_by.enable_via_menu "Project"

      # Collapse Foo section
      within(".wp-table--group-header", text: "My Project No.") { find(".expander").click }

      # Folding will lead to having milestones presented within the group row
      expect(page).to have_css(".-group-row .timeline-element.milestone")

      # Check hover labels (milestone)
      milestone = find(".timeline-element.milestone")
      milestone.hover

      expect(milestone).to have_css(".labelHoverLeft.not-empty")
      expect(milestone).to have_css(".labelHoverRight.not-empty", text: milestone_work_package.subject)
      expect(milestone).to have_css(".labelLeft", visible: :hidden)
      expect(milestone).to have_css(".labelRight", visible: :hidden)
      expect(milestone).to have_css(".labelFarRight", visible: :hidden)

      # Unfold Group rows
      within(".wp-table--group-header", text: "My Project No.") { find(".expander").click }

      expect(page).to have_no_css(".-group-row .timeline-element")

      click_button(accessible_name: "Collapse or expand groups", exact: true)
      within(:menu, "Collapse or expand groups") do
        find(:menuitem, "Collapse all", exact: true).click
      end

      # Will again fold all rows so the milestone elements should again be present
      expect(page).to have_css(".-group-row .timeline-element.milestone")
    end

    it "opens the fold menu from the keyboard and returns focus to its button on Escape" do
      wp_table.visit_query(query)
      group_by.enable_via_menu "Project"

      send_keys_without_click(find(:button, accessible_name: "Collapse or expand groups", exact: true), :enter)
      expect(page).to have_selector(:menuitem, "Collapse all", focused: true)

      Components::WorkPackages::ContextMenu.new.press_escape
      expect(page).to have_no_menu
      expect(page).to have_button(accessible_name: "Collapse or expand groups", exact: true, focused: true)
    end
  end
end
