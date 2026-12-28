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
require_relative "../shared_custom_field_expectations"

RSpec.describe "work package custom fields of type hierarchy", :js do
  shared_let(:admin) { create(:admin) }
  let(:custom_field_index_page) { Pages::CustomFields::Index.new }
  let(:new_custom_field_page) { Pages::CustomFields::New.new }
  let(:hierarchy_page) { Pages::CustomFields::Hierarchy.new }

  current_user { admin }

  it "lets you create, update and delete a custom field of type hierarchy", with_ee: [:custom_field_hierarchies] do
    # region CustomField creation
    custom_field_index_page.visit!

    custom_field_index_page.click_to_create_new_custom_field("Hierarchy")

    hierarchy_name = "Stormtrooper Organization"
    fill_in "Name", with: hierarchy_name
    click_on "Save"

    expect(page).to have_text("Successful creation.")

    CustomField.find_by(name: hierarchy_name).tap do |custom_field|
      hierarchy_page.add_custom_field_state(custom_field)
    end
    hierarchy_page.expect_current_path

    # endregion

    # region Edit the details of the custom field

    expect(page).to have_test_selector("op-custom-fields--top-banner")
    expect(page).to have_css(".PageHeader-title", text: hierarchy_name)

    # Now, that was the wrong name, so I can change it to the correct one
    hierarchy_name = "Imperial Organization"
    fill_in "Name", with: "", fill_options: { clear: :backspace }
    fill_in "Name", with: hierarchy_name
    click_on "Save"

    expect(page).to have_heading(hierarchy_name)

    # endregion

    # region Adding items to the hierarchy

    # Now we want to create our first hierarchy items
    hierarchy_page.switch_tab "Values"
    hierarchy_page.expect_current_path
    expect(page).to have_test_selector("op-custom-fields--hierarchy-items-blankslate")

    within("sub-header") { click_on "Value" }
    expect(page).not_to have_test_selector("op-custom-fields--hierarchy-items-blankslate")
    fill_in "Value label", with: "Stormtroopers"
    fill_in "Short name", with: "ST"
    click_on "Save"
    expect(page).not_to have_test_selector("op-custom-fields--hierarchy-items-blankslate")
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 1)
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: "Stormtroopers")
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: "(ST)")

    # And the inline form should still be there
    expect(page).to have_test_selector("op-custom-fields--new-item-form")

    # Can I add the same item again?
    fill_in "Value label", with: "Stormtroopers"
    click_on "Save"
    within_test_selector("op-custom-fields--new-item-form") do
      expect(page).to have_css(".FormControl-inlineValidation", text: "Label must be unique within the same hierarchy level")
    end

    # Is the form cancelable?
    fill_in "Value label", with: "Dark Troopers"
    click_on "Cancel"
    expect(page).not_to have_test_selector("op-custom-fields--new-item-form")
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 1)
    expect(page).not_to have_test_selector("op-custom-fields--hierarchy-item", text: "Dark Troopers")

    # endregion

    # region Deleting items from the hierarchy

    # What happens if I added a wrong item?
    click_on "Value"
    fill_in "Value label", with: "Phoenix Squad"
    click_on "Save"
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 2)
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: "Phoenix Squad")
    hierarchy_page.open_action_menu_for("Phoenix Squad")
    click_on "Delete"
    expect(page).to have_test_selector("op-custom-fields--delete-item-dialog")
    check "I understand that this deletion cannot be reversed.", allow_label_click: true
    expect(page).to have_checked_field("I understand that this deletion cannot be reversed.")
    expect(page).to have_button("Delete permanently", disabled: false)
    click_on "Delete permanently"
    expect(page).not_to have_test_selector("op-custom-fields--delete-item-dialog")
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 1)
    expect(page).not_to have_test_selector("op-custom-fields--hierarchy-item", text: "Phoenix Squad")

    # Can I cancel the deletion?
    hierarchy_page.open_action_menu_for("Stormtroopers")
    click_on "Delete"
    expect(page).to have_test_selector("op-custom-fields--delete-item-dialog")
    click_on "Cancel"
    expect(page).not_to have_test_selector("op-custom-fields--delete-item-dialog")
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: "Stormtroopers")

    # endregion

    # region Status check and cleanup

    # And is the blue banner gone, now that I have added some items?
    hierarchy_page.switch_tab "Details"
    expect(page).not_to have_test_selector("op-custom-fields--top-banner")

    # Finally, we delete the custom field ... I'm done with this ...
    custom_field_index_page.visit!
    expect(page).to have_row(hierarchy_name)
    within(".Box-row", text: hierarchy_name) do
      page.find_test_selector("custom-field-delete-button").click
    end
    within_dialog("Delete custom field #{hierarchy_name}") do
      click_on "Delete"
    end
    expect(page).to have_no_text(hierarchy_name)

    # endregion
  end

  it "lets you add sub-values through the context menu", with_ee: [:custom_field_hierarchies] do
    custom_field = create(:hierarchy_wp_custom_field, name: "Imperial Organization")
    root = custom_field.hierarchy_root

    root.children.create(label: "Stormtroopers", short: "ST")
    root.children.create(label: "Imperial Navy", short: "IN")

    login_as admin
    custom_field_index_page.visit!

    hierarchy_page.add_custom_field_state(custom_field)
    click_on custom_field.name

    hierarchy_page.switch_tab "Values"
    hierarchy_page.expect_current_path
    expect(page).not_to have_test_selector("op-custom-fields--hierarchy-items-blankslate")
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 2)

    hierarchy_page.open_action_menu_for("Stormtroopers")
    click_on "Add sub-value"

    expect(page).to have_test_selector("op-custom-fields--new-item-form")
    fill_in "Value label", with: "Snowtroopers"
    fill_in "Short name", with: "SnT"
    click_on "Save"

    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 1)
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: "Snowtroopers")

    within('[data-test-selector="hierarchy-breadcrumbs"]') { click_on "Imperial Organization" }
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 2)
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: "Imperial Navy")
    expect(page).to have_test_selector("op-custom-fields--hierarchy-item", text: "Stormtroopers\n(ST)\n1 sub-value")
  end

  context "when navigating the hierarchy", with_ee: [:custom_field_hierarchies] do
    let(:custom_field) { create(:wp_custom_field, :hierarchy, name: "Hogwarts") }
    let!(:root) { custom_field.hierarchy_root }
    let!(:ravenclaw) { create(:hierarchy_item, parent: root, label: "Ravenclaw") }
    let!(:slytherin) { create(:hierarchy_item, parent: root, label: "Slytherin") }
    let!(:hufflepuff) { create(:hierarchy_item, parent: root, label: "Hufflepuff") }
    let!(:gryffindor) { create(:hierarchy_item, parent: root, label: "Gryffindor") }
    let!(:luna) { create(:hierarchy_item, parent: ravenclaw, label: "Luna Lovegood") }
    let!(:harry) { create(:hierarchy_item, parent: gryffindor, label: "Harry Potter") }
    let!(:hermione) { create(:hierarchy_item, parent: gryffindor, label: "Hermione Granger") }
    let(:tree_view) { Components::TreeView.new }

    before do
      custom_field.reload
      hierarchy_page.add_custom_field_state(custom_field)
      visit custom_field_item_path(root.custom_field_id, gryffindor)
    end

    it "can navigate and keep the tab selection (regression #63921)", with_ee: [:custom_field_hierarchies] do
      # Expect items to be loaded and the tab nav to be selected correctly
      expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 2)
      hierarchy_page.expect_tab "Values"

      # Navigating to an item will keep the tab nav selection
      page.find_test_selector("op-custom-fields--hierarchy-item", text: "Hermione Granger").click
      hierarchy_page.expect_tab "Values"
    end

    it "can use the TreeView for navigation", with_ee: [:custom_field_hierarchies] do
      expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 2)

      # Expect the current item to be selected
      tree_view.should_have_active_item("Gryffindor")

      # All other nodes are collapsed initially
      tree_view.should_have_collapsed_node("Ravenclaw")

      # Navigate to another item
      tree_view.open_node "Ravenclaw"
      tree_view.click_node "Luna Lovegood"

      # Expect tree and page to update
      tree_view.should_have_active_item("Luna Lovegood")
      tree_view.should_have_open_node("Ravenclaw")
      tree_view.should_have_collapsed_node("Gryffindor")

      expect(page).to have_test_selector("op-custom-fields--hierarchy-item", count: 0)
      hierarchy_page.expect_tab "Values"
    end
  end

  context "when reordering items", with_ee: [:custom_field_hierarchies] do
    let(:custom_field) { create(:hierarchy_wp_custom_field, name: "Hogwarts") }
    let(:root) { custom_field.hierarchy_root }

    before do
      %w[Ravenclaw Slytherin Hufflepuff].each { |label| create(:hierarchy_item, parent: root, label:) }
      visit custom_field_items_path(custom_field)
      hierarchy_page.expect_items_in_order("Ravenclaw", "Slytherin", "Hufflepuff")
    end

    # The second drag follows a morph on purpose, which has to keep the rows wired.
    it "reorders by dragging twice across a morph", :selenium do
      hierarchy_page.drag_item("Ravenclaw", after: "Slytherin")
      hierarchy_page.expect_items_in_order("Slytherin", "Ravenclaw", "Hufflepuff")

      hierarchy_page.drag_item("Slytherin", after: "Hufflepuff")
      hierarchy_page.expect_items_in_order("Ravenclaw", "Hufflepuff", "Slytherin")

      refresh
      hierarchy_page.expect_items_in_order("Ravenclaw", "Hufflepuff", "Slytherin")
    end

    it "moves an item to the start when dropping it on the list header", :selenium do
      hierarchy_page.drag_item_to_list_header("Slytherin")
      hierarchy_page.expect_items_in_order("Slytherin", "Ravenclaw", "Hufflepuff")

      refresh
      hierarchy_page.expect_items_in_order("Slytherin", "Ravenclaw", "Hufflepuff")
    end

    it "reorders through the action menu twice across a morph" do
      hierarchy_page.open_action_menu_for("Hufflepuff")
      expect(page).to have_no_selector(:menuitem, "Move down")
      expect(page).to have_no_selector(:menuitem, "Move to bottom")
      page.find(:menuitem, "Move to top").click
      hierarchy_page.expect_items_in_order("Hufflepuff", "Ravenclaw", "Slytherin")

      hierarchy_page.open_action_menu_for("Hufflepuff")
      expect(page).to have_no_selector(:menuitem, "Move to top")
      expect(page).to have_no_selector(:menuitem, "Move up")
      page.find(:menuitem, "Move down").click
      hierarchy_page.expect_items_in_order("Ravenclaw", "Hufflepuff", "Slytherin")

      refresh
      hierarchy_page.expect_items_in_order("Ravenclaw", "Hufflepuff", "Slytherin")
    end
  end

  it_behaves_like "hierarchy custom fields on index page", "Work packages"

  context "with enterprise token", with_ee: [:custom_field_hierarchies] do
    it_behaves_like "expected fields for the custom field's format", "Work packages", "Hierarchy"
  end
end
