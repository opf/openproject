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

RSpec.describe "Type creation wizard", :js do
  shared_let(:admin) { create(:admin) }
  shared_let(:project_role) { create(:project_role) }
  shared_let(:backlog) { create(:status, name: "Backlog") }

  before { login_as(admin) }

  # There is no flash message; a completed step's sidebar marker turning into the check is what
  # tells us its submission was accepted. Asserting the completed step's own state (rather than
  # the next step's content) keeps the specs correct if the order changes.
  def expect_step_saved(step)
    within_test_selector("wizard-step-#{step}") do
      expect(page).to have_css(".octicon-check-circle-fill")
    end
  end

  def start_wizard
    visit types_path
    click_on I18n.t("activerecord.attributes.work_package.type")
    click_on I18n.t("types.creation_wizard.start.submit")
  end

  def complete_details_step(name, default_status: "Backlog")
    fill_in Type.human_attribute_name(:name), with: name
    select default_status, from: "Default status" if default_status
    click_on I18n.t(:button_continue)

    expect_step_saved(:details)

    Type.find_by!(name:)
  end

  it "starts the new type on a workflow that already exists" do
    existing = create(:type, name: "Feature").default_variant.workflow
    existing.update!(name: "Standard flow")

    start_wizard
    expect(page).to have_no_field("Default status")
    type = complete_details_step("Incident", default_status: nil)

    expect(type.default_variant.workflow).to eq(existing)
    expect(Workflow.where(name: "Incident workflow")).to be_empty
  end

  it "starts the new type on a workflow another type already uses" do
    create(:named_workflow, name: "Aardvark flow")
    shared = create(:type, name: "Feature").default_variant.workflow
    shared.update!(name: "Standard flow")
    create(:type, name: "Task").default_variant.update!(workflow: shared)

    start_wizard
    type = complete_details_step("Incident", default_status: nil)

    expect(type.default_variant.workflow).to eq(shared)
    expect(Workflow.where(name: "Incident workflow")).to be_empty

    visit type_creation_wizard_path(type, step: :workflows)

    expect(page).to have_css("[data-test-selector='workflow-choice-existing']:checked", visible: :all)
    expect(page).to have_test_selector("workflow-selector", text: "Standard flow")
  end

  it "guides the admin through creating a type" do
    start_wizard

    expect(page).to have_text(I18n.t("types.creation_wizard.create_type"))
    expect(page).to have_field(Type.human_attribute_name(:is_milestone), disabled: false)

    type = complete_details_step("Incident")

    expect(page).to have_text(I18n.t("types.edit.defaults.description.label"))
    click_on I18n.t(:button_continue)
    expect_step_saved(:defaults)

    expect(page).to have_heading("Form")
    expect(page).to have_css("[data-test-selector='form_configuration-choice-existing']:checked", visible: :all)
    click_on I18n.t(:button_continue)
    within_dialog I18n.t("form_configurations.form.save_title") do
      expect(page).to have_field("Form name", with: "Incident form")
      fill_in "Form name", with: "Incident intake"
      click_on I18n.t(:button_save)
    end

    expect_step_saved(:form_configuration)

    expect(page).to have_heading("Workflow")
    expect(page).to have_text(I18n.t("admin.workflows.tabs.always"))
    click_on I18n.t(:button_continue)
    within_dialog I18n.t("workflows.form.save_title") do
      fill_in "Workflow name", with: "Incident flow"
      click_on I18n.t(:button_save)
    end

    expect_step_saved(:workflows)

    expect(page).to have_heading("Project attributes")
    click_on I18n.t(:button_continue)
    expect_step_saved(:project_attributes)

    click_on I18n.t(:button_continue)
    expect_step_saved(:projects)

    expect(page).to have_heading("Generate PDF")
    click_on I18n.t("types.creation_wizard.finish")

    expect_flash(message: I18n.t("types.creation_wizard.success"))
    expect(page).to have_current_path(types_path)
    expect(type.reload.name).to eq("Incident")
    expect(type.default_variant.form_configuration.name).to eq("Incident intake")
  end

  it "creates a type with the core settings editable" do
    start_wizard

    expect(page).to have_text(I18n.t("types.creation_wizard.create_type"))
    expect(page).to have_field(Type.human_attribute_name(:is_milestone), disabled: false)

    fill_in Type.human_attribute_name(:name), with: "Incident"
    select "Backlog", from: "Default status"
    check Type.human_attribute_name(:is_milestone)
    click_on I18n.t(:button_continue)

    expect_step_saved(:details)
    expect(Type.find_by(name: "Incident")).to have_attributes(is_milestone: true)
  end

  it "asks for the default status of the new type's workflow when there is none to reuse" do
    start_wizard

    expect(page).to have_select("Default status", selected: "Please select", required: true)

    fill_in Type.human_attribute_name(:name), with: "Incident"
    select "Backlog", from: "Default status"
    click_on I18n.t(:button_continue)

    expect_step_saved(:details)
    expect(Type.find_by!(name: "Incident").default_variant.workflow.default_status).to eq(backlog)
  end

  it "persists the defaults step through the wizard footer" do
    start_wizard
    type = complete_details_step("Critical")

    visit type_creation_wizard_path(type, step: :defaults)

    Components::WysiwygEditor.new.set_markdown("Reproduce the bug first")
    click_on I18n.t(:button_continue)

    expect_step_saved(:defaults)
    expect(type.default_variant.reload.default_work_package_description).to eq("Reproduce the bug first")
  end

  describe "the projects step" do
    shared_let(:plant) { create(:project, name: "Plant") }
    shared_let(:office) { create(:project, name: "Office") }

    let(:type) { Type.find_by!(name: "Incident") }

    def visit_projects_step
      start_wizard
      complete_details_step("Incident", default_status: nil)
      visit type_creation_wizard_path(type, step: :projects)
    end

    def expect_on_projects_step
      expect(page).to have_current_path(/step=projects/)
      expect(page).to have_heading(I18n.t("types.creation_wizard.steps.projects"))
    end

    it "enables the type in the projects added through the dialog" do
      visit_projects_step

      find_test_selector("type-projects-add-button").click
      within_test_selector(WorkPackageTypes::ProjectsTab::AddFormComponent::DIALOG_ID) do
        find(:role, :treeitem, accessible_name: "Plant").click
        click_on I18n.t(:button_add)
      end

      within("#project-table") { expect(page).to have_text("Plant") }
      expect_on_projects_step
      expect(type.projects).to contain_exactly(plant)

      click_on I18n.t(:button_continue)
      expect_step_saved(:projects)
    end

    it "enables the type everywhere and narrows the list by name" do
      visit_projects_step

      find_test_selector("type-projects-enable-all").click

      within("#project-table") { expect(page).to have_text("Plant").and have_text("Office") }
      expect(type.projects).to contain_exactly(plant, office)

      fill_in I18n.t("projects.index.search.label"), with: "Off"

      within("#project-table") { expect(page).to have_no_text("Plant") }
      expect_on_projects_step
    end
  end

  describe "adding a variant" do
    shared_let(:bug_type) { create(:type, name: "Bug") }

    def start_variant_wizard
      visit type_variants_path(type_id: bug_type.id)
      find_test_selector("add-type-variant").click
      click_on I18n.t("types.creation_wizard.start.submit")
    end

    it "keeps the wizard on the variant when a sidebar step is clicked" do
      start_variant_wizard

      fill_in TypeVariant.human_attribute_name(:variant_name), with: "Hardware"
      click_on I18n.t(:button_continue)

      expect_step_saved(:details)
      variant = bug_type.variants.reload.find_by!(variant_name: "Hardware")

      find_test_selector("wizard-step-details").click

      expect(page).to have_text(I18n.t("types.creation_wizard.add_variant", name: bug_type.name))
      expect(page).to have_field(TypeVariant.human_attribute_name(:variant_name), with: "Hardware")
      expect(page).to have_current_path(
        type_variant_creation_wizard_path(type_id: bug_type.id, variant_id: variant.id, step: :details,
                                          back_url: type_variants_path(type_id: bug_type.id))
      )
    end

    it "keeps the wizard on the variant when going back through the footer" do
      start_variant_wizard

      fill_in TypeVariant.human_attribute_name(:variant_name), with: "Hardware"
      click_on I18n.t(:button_continue)

      expect_step_saved(:details)
      click_on I18n.t(:button_back)

      expect(page).to have_text(I18n.t("types.creation_wizard.add_variant", name: bug_type.name))
      expect(page).to have_field(TypeVariant.human_attribute_name(:variant_name), with: "Hardware")
    end
  end
end
