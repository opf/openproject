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

RSpec.describe "Work package variants index", :js do
  include_context "with axe on Cuprite"

  shared_let(:admin) { create(:admin) }
  shared_let(:bug_type) { create(:type, name: "Bug") }
  shared_let(:feature_type) { create(:type, name: "Feature") }
  shared_let(:zeta_variant) { create(:type_variant, type: bug_type, variant_name: "Zeta variant") }
  shared_let(:alfa_variant) { create(:type_variant, type: bug_type, variant_name: "Alpha variant") }

  let(:index_page) { Pages::Types::Index.new }

  let(:banner_text) do
    I18n.t("types.index.migrated_variants_banner.text",
           label: I18n.t("types.index.created_by_migration"))
        .sub(/\[.+\z/m, "")
        .squish
  end

  before { login_as(admin) }

  it "is accessible" do
    visit types_path(expand: bug_type.id)

    expect(page).to have_heading bug_type.name, level: 3, count: 1
    expect(page).to be_axe_clean
  end

  it "makes only types draggable via a drag handle" do
    visit types_path

    expect(page).to have_text(bug_type.name)
    expect(page).to have_text(feature_type.name)

    [bug_type, feature_type].each do |type|
      expect(index_page.type_group(type))
        .to have_button(accessible_name: "Drag to reorder", count: 1, visible: :all)
    end
  end

  it "links a type's header to its settings page" do
    visit types_path

    expect(page).to have_link(bug_type.name, href: type_settings_path(type_id: bug_type.id))
  end

  it "links a variant to its settings page, as a type's header links to its own" do
    visit types_path(expand: bug_type.id)

    expect(page).to have_link(
      alfa_variant.variant_name,
      href: type_variant_settings_path(type_id: bug_type.id, variant_id: alfa_variant.id)
    )
  end

  it "counts a type's named variants in a badge on its header" do
    visit types_path

    index_page.within_type_header(bug_type) do
      expect(page).to have_css(".Counter", text: "2")
    end

    index_page.within_type_header(feature_type) do
      expect(page).to have_no_css(".Counter")
    end
  end

  it "badges the type that is activated in new projects" do
    feature_type.default_variant.update!(enabled_in_new_projects: true)

    visit types_path

    index_page.within_type_header(feature_type) do
      expect(page).to have_css(".Label", text: I18n.t("types.index.enabled_in_new_projects"))
    end

    index_page.within_type_header(bug_type) do
      expect(page).to have_no_css(".Label", text: I18n.t("types.index.enabled_in_new_projects"))
    end
  end

  it "offers configure, move and delete on a type" do
    visit types_path

    index_page.within_actions_menu(bug_type) do |menu|
      expect(menu).to have_selector(:menuitem, "Configure")
      expect(menu).to have_selector(:menuitem, "Move", exact: true)
      expect(menu).to have_selector(:menuitem, "Delete")
    end
  end

  it "offers configure and delete on a variant" do
    visit types_path(expand: bug_type.id)

    within(".Box-row", text: alfa_variant.variant_name) do
      find("action-menu > button").click

      expect(page).to have_link(
        I18n.t(:button_configure),
        href: type_variant_settings_path(type_id: bug_type.id, variant_id: alfa_variant.id)
      )
      expect(page).to have_link(I18n.t(:button_delete))
    end
  end

  it "expands the group named by the expand param" do
    visit types_path(expand: bug_type.id)

    expect(page).to have_link(alfa_variant.variant_name)
    expect(page).to have_link(zeta_variant.variant_name)
  end

  it "lists a group's variants alphabetically" do
    visit types_path

    expect(page).to have_link(alfa_variant.variant_name, visible: :all)
    expect(page).to have_link(zeta_variant.variant_name, visible: :all)
    expect(page.body.index(alfa_variant.variant_name)).to be < page.body.index(zeta_variant.variant_name)
  end

  it "adds a variant to a type from the group's add-variant row" do
    visit types_path(expand: bug_type.id)

    within(index_page.type_group(bug_type)) do
      click_on I18n.t("types.index.add_variant", name: bug_type.name)
    end

    expect(page).to have_text(I18n.t("types.creation_wizard.add_variant", name: bug_type.name))
    click_on I18n.t("types.creation_wizard.start.submit")

    fill_in TypeVariant.human_attribute_name(:variant_name), with: "Hardware"
    click_on I18n.t(:button_continue)

    wait_for { bug_type.reload.variants.non_default_variants.pluck(:variant_name) }
      .to contain_exactly("Alpha variant", "Zeta variant", "Hardware")
  end

  it "returns to the index when the add-variant wizard is cancelled" do
    visit types_path(expand: bug_type.id)

    within(index_page.type_group(bug_type)) do
      click_on I18n.t("types.index.add_variant", name: bug_type.name)
    end

    expect(page).to have_text(I18n.t("types.creation_wizard.add_variant", name: bug_type.name))

    click_on I18n.t(:button_cancel), match: :first

    expect(page).to have_current_path(types_path)
  end

  it "duplicates a type from its action menu" do
    visit types_path

    index_page.within_actions_menu(bug_type) { |menu| menu.find(:menuitem, "Duplicate").click }

    expect(page).to have_text(I18n.t("types.index.duplicate_notice", name: bug_type.name))
    expect(page).to have_text(I18n.t("types.index.duplicate_name", name: bug_type.name))
    expect(Type.exists?(name: I18n.t("types.index.duplicate_name", name: bug_type.name))).to be(true)
  end

  # Native HTML5 drag and drop needs CDP drag interception on Cuprite (AGILE-335)
  it "reorders types via drag and drop", :selenium do
    visit types_path

    expect(bug_type.position).to be < feature_type.position

    wait_for_turbo_stream { index_page.drag(feature_type, before: bug_type) }

    wait_for { feature_type.reload.position }.to be < bug_type.reload.position
  end

  it "reorders a type via the async 'Move' submenu" do
    visit types_path

    expect(bug_type.position).to be < feature_type.position

    index_page.move(feature_type, "Move to top")

    expect(page).to have_text("Successful update.")
    expect(feature_type.reload.position).to be < bug_type.reload.position
  end

  it "stays on the index with the type still expanded after deleting an unused variant" do
    visit types_path(expand: bug_type.id)

    within(".Box-row", text: alfa_variant.variant_name) do
      find("action-menu > button").click
      click_on I18n.t(:button_delete)
    end

    within("#unused-variant-deletion-dialog[open]") do
      click_on I18n.t(:button_delete)
    end

    expect(page).to have_text(I18n.t(:notice_successful_delete))
    expect(page).to have_current_path(types_path, ignore_query: true)
    expect(page).to have_link(zeta_variant.variant_name)
    expect(page).to have_no_link(alfa_variant.variant_name)
    expect(TypeVariant).not_to exist(id: alfa_variant.id)
  end

  describe "deleting a variant that projects still apply" do
    shared_let(:project) { create(:project, types: [bug_type]) }

    before { project.project_types.find_by(type: bug_type).update!(variant: zeta_variant) }

    it "migrates the applying projects to a chosen sibling, then deletes it" do
      visit types_path(expand: bug_type.id)

      within(".Box-row", text: zeta_variant.variant_name) do
        find("action-menu > button").click
        click_on I18n.t(:button_delete)
      end

      within("##{WorkPackageTypes::Types::VariantDeletionDialogComponent::DIALOG_ID}") do
        select alfa_variant.composite_name, from: I18n.t("projects.settings.types.switch.target_label")
        click_on I18n.t(:button_delete)
      end

      expect(page).to have_text(I18n.t(:notice_successful_delete))
      expect { zeta_variant.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect(project.project_types.find_by(type: bug_type).variant).to eq(alfa_variant)
    end
  end

  it "filters the listed types by name" do
    visit types_path

    expect(page).to have_text(bug_type.name)

    index_page.filter_by_name("Feature")

    expect(page).to have_text(feature_type.name)
    expect(page).to have_no_text(bug_type.name)
  end

  it "leaves the search field alone while the list reloads" do
    visit types_path

    index_page.filter_by_name("Feature")

    expect(page).to have_no_text(bug_type.name)
    expect(page).to have_css("input[name='query']:focus")
  end

  it "takes the move actions away while the name filter is on" do
    visit types_path

    index_page.filter_by_name("Feature")

    expect(page).to have_no_text(bug_type.name)

    index_page.within_actions_menu(feature_type) do
      expect(page).to have_selector(:menuitem, I18n.t(:button_delete), exact: true)
      expect(page).to have_no_selector(:menuitem, I18n.t(:button_move), exact: true)
    end

    expect(index_page.type_group(feature_type))
      .to have_no_selector(:button, accessible_name: I18n.t("drag_handle.button_drag"))
  end

  it "says so when the name filter matches no type" do
    visit types_path

    index_page.filter_by_name("Nothing by this name")

    expect(page).to have_text(I18n.t("types.index.filter_no_results"))
  end

  it "labels a variant a migration created" do
    converted = create(:type_variant, type: bug_type, variant_name: "Converted", created_by_migration: true)

    visit types_path(expand: bug_type.id)

    within(".Box-row", text: converted.variant_name) do
      expect(page).to have_css(".Label--attention", text: I18n.t("types.index.created_by_migration"))
    end

    within(".Box-row", text: alfa_variant.variant_name) do
      expect(page).to have_no_css(".Label--attention")
    end
  end

  it "finds a type by one of its variant names, listing the matching variants only" do
    visit types_path

    index_page.filter_by_name(zeta_variant.variant_name)

    expect(page).to have_text(bug_type.name)
    expect(page).to have_no_text(feature_type.name)
    expect(page).to have_link(
      zeta_variant.variant_name,
      href: type_variant_settings_path(type_id: bug_type.id, variant_id: zeta_variant.id)
    )
    expect(page).to have_no_text(alfa_variant.variant_name)
  end

  it "lists every variant of a type the name filter matches by its own name" do
    visit types_path

    index_page.filter_by_name(bug_type.name)

    expect(page).to have_text(zeta_variant.variant_name)
    expect(page).to have_text(alfa_variant.variant_name)
  end

  describe "the migration filter" do
    shared_let(:converted) do
      create(:type_variant, type: bug_type, variant_name: "Converted", created_by_migration: true)
    end

    def filter_migrated
      within_test_selector("types-migration-filter") do
        click_on I18n.t("types.edit.variants.created_by_migration_filter.migrated")
      end
    end

    it "narrows the list to the variants a migration created" do
      visit types_path

      filter_migrated

      expect(page).to have_text(converted.variant_name)
      expect(page).to have_no_text(zeta_variant.variant_name)
      expect(page).to have_no_text(feature_type.name)
      expect(page).to have_css(".SegmentedControl-item--selected",
                               text: I18n.t("types.edit.variants.created_by_migration_filter.migrated"))
    end

    it "carries the filter into a type's project-specific variants" do
      project = create(:project, types: [bug_type])
      create(:project_owned_type_variant, type: bug_type, project:, variant_name: "Owned",
                                          created_by_migration: true)
      create(:project_owned_type_variant, type: bug_type, project:, variant_name: "Authored")

      visit types_path

      filter_migrated

      expect(page).to have_link(I18n.t("types.index.project_variants_count", count: 1),
                                href: type_variants_path(type_id: bug_type.id, created_by_migration: "t"))
    end
  end

  it "explains on a banner what the migrated variants are" do
    create(:type_variant, type: bug_type, variant_name: "Converted", created_by_migration: true)

    visit types_path

    expect(page).to have_test_selector("migrated-variants-banner", text: banner_text)
  end

  it "leaves the banner and the migration filter out when no variant came from a migration" do
    visit types_path

    expect(page).to have_no_test_selector("migrated-variants-banner")
    expect(page).to have_no_test_selector("types-migration-filter")
  end
end
