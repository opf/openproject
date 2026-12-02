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
require "support/pages/projects/settings/work_package_types"

RSpec.describe "Project settings work package types", :js do
  include_context "with axe on Cuprite"

  include Components::Autocompleter::NgSelectAutocompleteHelpers

  shared_let(:epic) { create(:type, name: "Epic") }
  shared_let(:design) { create(:type_variant, type: epic, variant_name: "Design") }
  shared_let(:blueprint) { create(:type_variant, type: epic, variant_name: "Blueprint") }
  shared_let(:bug) { create(:type, name: "Bug") }
  shared_let(:milestone) { create(:type, name: "Milestone") }
  shared_let(:feature) { create(:type, name: "Feature") }
  shared_let(:research) { create(:type_variant, type: feature, variant_name: "Research") }

  let(:project) { create(:project, types: [design, bug]) }
  let(:settings_page) { Pages::Projects::Settings::WorkPackageTypes.new(project) }

  current_user do
    permissions = %i[edit_project manage_types manage_project_variants view_work_packages]

    create(:user, member_with_permissions: { project => permissions })
  end

  before { settings_page.visit! }

  it "lists each active type, naming the variant the project applies" do
    settings_page.expect_type_row(design, variant_name: "Design")
    settings_page.expect_type_row(bug.default_variant)
  end

  it "is accessible" do
    expect(page).to have_test_selector("project-types-row-#{design.id}")
    expect(page).to be_axe_clean
  end

  it "searches enabled types and their available variants by name" do
    settings_page.filter_by_name("pic")

    settings_page.expect_no_type_row(bug.default_variant)
    expect(page).to have_text(blueprint.variant_name)
    expect(page).to have_text(design.variant_name)

    settings_page.filter_by_name("BLUE")

    expect(page).to have_no_text(design.variant_name)
    expect(page).to have_text(blueprint.variant_name)

    settings_page.filter_by_name("")

    settings_page.expect_type_row(bug.default_variant)
  end

  it "activates a type through the dialog" do
    add_type("Milestone")

    settings_page.expect_type_row(milestone.default_variant)
    expect(project.enabled_types).to include(milestone)
  end

  it "activates a variant through the dialog" do
    add_type("Research", select_text: "Feature: Research")

    settings_page.expect_type_row(research, variant_name: "Research")
    expect(project.enabled_types).to include(feature)
    expect(project.project_types.find_by(type: feature).variant).to eq(research)
  end

  context "with variants owned by projects" do
    let!(:own_variant) do
      create(:project_owned_type_variant, type: milestone, project:, variant_name: "Ours")
    end
    let!(:foreign_variant) do
      create(:project_owned_type_variant, type: milestone, project: create(:project), variant_name: "Theirs")
    end

    it "offers this project's variant but not another project's" do
      page.find("[data-test-selector='project-types-add-button']").click
      expect(page).to have_text("Add type")

      autocompleter = page.find("[data-test-selector='project-types-add-select']")
      search_autocomplete(autocompleter, query: "Milestone")

      expect_ng_option(autocompleter, "Milestone: Ours")
      expect_no_ng_option(autocompleter, "Milestone: Theirs")
    end
  end

  it "removes a type that has no work packages" do
    settings_page.remove_type(bug.default_variant)

    settings_page.expect_no_type_row(bug.default_variant)
    expect(project.enabled_types).not_to include(bug)
  end

  it "removes a type the project applies through a named variant" do
    settings_page.remove_type(design)

    settings_page.expect_no_type_row(design)
    expect(project.enabled_types).not_to include(epic)
    expect(project.project_types.where(type: epic)).to be_empty
  end

  context "when work packages of that type exist" do
    let!(:work_package) { create(:work_package, project:, type: bug) }

    it "refuses the removal and explains why" do
      settings_page.remove_type(bug.default_variant)

      refusal = %(Unable to remove "Bug" from project "#{project.name}" \
because it's still in use by work packages)

      expect_flash(type: :error, message: refusal)
      settings_page.expect_type_row(bug.default_variant)
      expect(project.enabled_types).to include(bug)
    end
  end

  describe "variants a migration created" do
    shared_let(:converted) do
      create(:type_variant, type: epic, variant_name: "Converted", created_by_migration: true)
    end

    def filter_migrated
      within_test_selector("project-types-migration-filter") do
        click_on I18n.t("types.edit.variants.created_by_migration_filter.migrated")
      end
    end

    it "labels them, leaving the authored ones unlabeled" do
      within_test_selector("project-types-variant-#{converted.id}") do
        expect(page).to have_css(".Label--attention", text: I18n.t("types.index.created_by_migration"))
      end

      within_test_selector("project-types-variant-#{design.id}") do
        expect(page).to have_no_css(".Label--attention")
      end
    end

    it "combines the name search with the migration filter" do
      filter_migrated
      expect(page).to have_no_text(design.variant_name)

      settings_page.filter_by_name("Design")
      expect(page).to have_text(I18n.t("types.index.filter_no_results"))

      settings_page.filter_by_name("Epic")
      expect(page).to have_text(converted.variant_name)
      expect(page).to have_no_text(design.variant_name)
    end

    it "filters the list down to them and back out again" do
      filter_migrated

      expect(page).to have_text(converted.variant_name)
      expect(page).to have_no_text(design.variant_name)
      expect(page).to have_css(".SegmentedControl-item--selected",
                               text: I18n.t("types.edit.variants.created_by_migration_filter.migrated"))

      within_test_selector("project-types-migration-filter") do
        click_on I18n.t("types.edit.variants.created_by_migration_filter.all")
      end

      expect(page).to have_text(design.variant_name)
      expect(page).to have_text(converted.variant_name)
    end
  end

  it "leaves the migration filter out when no variant came from a migration" do
    expect(page).to have_no_test_selector("project-types-migration-filter")
  end

  it "switches the project to a sibling variant" do
    work_package = create(:work_package, project:, type: epic)

    settings_page.switch_type(design, target: "Epic: Blueprint")

    expect_flash(message: "The project now uses Epic: Blueprint.")
    settings_page.expect_type_row(blueprint, variant_name: "Blueprint")
    settings_page.expect_no_type_row(design)
    expect(project.reload.project_types.find_by(type: epic).variant).to eq(blueprint)
    # The type stays the same, so the work packages storing it are none the wiser.
    expect(work_package.reload.type).to eq(epic)
  end

  it "switches the project from a named variant to the type's base" do
    settings_page.switch_type(design, target: "Epic")

    settings_page.expect_type_row(epic.default_variant)
    expect(project.reload.project_types.find_by(type: epic).variant).to eq(epic.default_variant)
  end

  it "opens on the type's own configuration, previewing the switch to it" do
    settings_page.open_switch_dialog(design)

    within(settings_page.switch_dialog) do
      expect(page).to have_text("Epic: Switch variant")
      expect(page).to have_select("New type or variant", selected: "Epic")
    end
    settings_page.expect_switch_impact("No fields or statuses are affected.")
  end

  # Reported under the select rather than as a flash, so the choice can be corrected where it
  # was made.
  it "refuses to apply the variant the project already uses" do
    settings_page.open_switch_dialog(design)
    settings_page.choose_switch_target("Epic: Design")
    settings_page.apply_switch

    within(settings_page.switch_dialog) do
      expect(page).to have_text("The project already uses this type or variant.")
      expect(page).to have_select("New type or variant", selected: "Epic: Design")
    end
    expect(project.reload.project_types.find_by(type: epic).variant).to eq(design)
  end

  it "does not offer the type's own configuration when the project already uses it" do
    settings_page.expect_no_switch_action(bug.default_variant)
  end

  context "with configurations that differ between the two variants" do
    before do
      # Each variant owns its configuration, so give them differing ones for the
      # report to have something to compare.

      design.attribute_groups = [["Details", %w[assignee]]]
      design.save!
      blueprint.attribute_groups = [["Details", %w[priority]]]
      blueprint.save!

      create(:work_package, project:, type: epic)
    end

    it "updates the impact as the chosen variant changes" do
      settings_page.open_switch_dialog(design)
      settings_page.expect_switch_impact("1 work package will use the new configuration")

      settings_page.choose_switch_target("Epic: Design")
      settings_page.expect_no_switch_impact

      settings_page.choose_switch_target("Epic: Blueprint")

      settings_page.expect_switch_impact("1 work package will use the new configuration")
      settings_page.expect_switch_impact("Fields that will be removed")
      settings_page.expect_switch_impact("Fields that will be added")
    end

    # The field sections keep their contents behind a disclosure. A status the target
    # cannot move a work package out of is the reason to call the switch off, so it has
    # to be readable without anybody thinking to expand anything.
    it "opens the statuses expanded while the field sections stay closed" do
      reachable = create(:status, name: "New")
      create(:workflow, type: blueprint, role: create(:project_role), old_status: reachable, new_status: reachable)
      create(:work_package, project:, type: epic, status: create(:status, name: "Blocked"))

      settings_page.open_switch_dialog(design)
      settings_page.choose_switch_target("Epic: Blueprint")

      settings_page.expect_switch_impact("Work packages without transitions")
      expect(settings_page.switch_dialog).to have_text("Blocked")
      expect(settings_page.switch_dialog).to have_no_text("Assignee")
    end
  end

  describe "deleting a variant the project owns" do
    let!(:owned) { create(:project_owned_type_variant, type: epic, project:, variant_name: "Ours") }

    before { settings_page.visit! }

    it "keeps the name filter applied after deletion" do
      settings_page.filter_by_name("Ours")
      expect(page).to have_no_text("Design")

      settings_page.delete_project_variant(owned)

      expect_flash(message: I18n.t(:notice_successful_delete))
      expect(page).to have_text(I18n.t("types.index.filter_no_results"))
    end

    it "stays on the page with the type still expanded" do
      expect(page).to have_text("Ours")

      settings_page.delete_project_variant(owned)

      expect_flash(message: I18n.t(:notice_successful_delete))
      expect(page).to have_current_path(settings_page.path, ignore_query: true)
      expect(page).to have_no_text("Ours")
      expect(page).to have_text("Design")
      expect(TypeVariant).not_to exist(owned.id)
    end
  end

  describe "deleting a variant while the migration filter is on" do
    let!(:migrated) do
      create(:project_owned_type_variant, type: epic, project:, variant_name: "Imported", created_by_migration: true)
    end
    let!(:kept) do
      create(:project_owned_type_variant, type: epic, project:, variant_name: "Imported too", created_by_migration: true)
    end

    before { settings_page.visit! }

    it "keeps the migration filter applied after the deletion" do
      within_test_selector("project-types-migration-filter") do
        click_on I18n.t("types.edit.variants.created_by_migration_filter.migrated")
      end
      expect(page).to have_text("Imported")
      expect(page).to have_no_text("Design")

      settings_page.delete_project_variant(migrated)

      expect(page).to have_no_css("[data-test-selector='project-types-variant-#{migrated.id}']")
      expect(page).to have_css(".SegmentedControl-item--selected",
                               text: I18n.t("types.edit.variants.created_by_migration_filter.migrated"))
      expect(page).to have_text("Imported too")
      expect(page).to have_no_text("Design")
      expect(TypeVariant).not_to exist(migrated.id)
    end
  end

  # Located by test selector because the tab nav above renders a "Types" link,
  # which Capybara's non-exact text matching would confuse with this button.
  def add_type(query, select_text: query)
    page.find("[data-test-selector='project-types-add-button']").click

    expect(page).to have_text("Add type")

    select_autocomplete(page.find("[data-test-selector='project-types-add-select']"),
                        query:,
                        select_text:)
    click_on "Add"
  end
end
