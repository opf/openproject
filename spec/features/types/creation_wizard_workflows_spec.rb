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

RSpec.describe "Type creation wizard workflows step", :js do
  include Toasts::Expectations
  include Workflows::EditHelpers

  let(:type) { create(:type) }
  let(:role) { create(:project_role) }
  let(:role2) { create(:project_role) }
  let(:admin) { create(:admin) }
  let(:statuses) { (1..3).map { create(:status) } }
  let!(:workflow) do
    create(:workflow, role_id: role.id, type_id: type.id,
                      old_status_id: statuses[0].id, new_status_id: statuses[1].id,
                      author: false, assignee: false)
  end

  current_user { admin }

  # Parallels Workflows::EditHelpers#visit_workflow_edit, but for the wizard
  def visit_workflow_wizard(roles: [], tab: nil, started: false)
    params = { step: :workflows }
    params[:started_workflow_id] = type.default_variant.workflow_id if started
    params[:role_ids] = roles.map(&:id) if roles.any?
    params[:tab] = tab if tab
    visit type_creation_wizard_path(type, **params)
  end

  def workflows_for(type, role)
    Workflows::StatusTransition.where(workflow_id: type.default_variant.workflow_id, role_id: role.id)
  end

  def name_workflow_and_continue(name)
    click_on I18n.t(:button_continue)

    within_dialog I18n.t("workflows.form.save_title") do
      fill_in "Workflow name", with: name
      click_on I18n.t(:button_save)
    end
  end

  it "persists the matrix, names the workflow and advances when clicking 'Continue'" do
    visit_workflow_wizard(roles: [role], started: true)

    expect(page).to have_field workflow_checkbox(1, 0), checked: false
    expect(workflows_for(type, role).count).to be 1

    check workflow_checkbox(1, 0)

    expect(page).to have_no_button "Save"
    name_workflow_and_continue("Bug flow")

    expect(page).to have_current_path(type_creation_wizard_path(type, step: :project_attributes,
                                                                      started_workflow_id: type.default_variant.workflow_id))
    expect(workflows_for(type, role).count).to be 2
    expect(type.default_variant.reload.workflow.name).to eq("Bug flow")
  end

  describe "naming the workflow on the way out" do
    it "opens on the name the workflow carries until someone changes it" do
      visit_workflow_wizard(roles: [role], started: true)
      click_on I18n.t(:button_continue)

      within_dialog I18n.t("workflows.form.save_title") do
        expect(page).to have_field("Workflow name", with: "#{type.name} workflow")
      end
    end

    it "stays on the step and says why when the name is taken" do
      create(:named_workflow, name: "Taken flow")

      visit_workflow_wizard(roles: [role], started: true)
      name_workflow_and_continue("Taken flow")

      expect(page).to have_text("Name has already been taken")
      expect(page).to have_current_query_params("step" => "workflows", "role_ids" => [role.id.to_s],
                                                "started_workflow_id" => type.default_variant.workflow_id.to_s)
    end

    it "asks for no name when the workflow belongs to another type as well" do
      other = create(:type, name: "Feature")
      type.default_variant.update!(workflow: other.default_variant.workflow)

      visit_workflow_wizard(roles: [role])
      click_on I18n.t(:button_continue)

      expect(page).to have_current_path(type_creation_wizard_path(type, step: :project_attributes))
      expect(other.default_variant.reload.workflow.name).to be_present
    end
  end

  it "keeps the first role's transitions when continuing from another role's empty tab" do
    visit_workflow_wizard(roles: [role2], started: true)

    expect(page).to have_heading "No status transitions configured"

    name_workflow_and_continue("Empty tab flow")

    expect(page).to have_current_path(type_creation_wizard_path(type, step: :project_attributes,
                                                                      started_workflow_id: type.default_variant.workflow_id))
    expect(workflows_for(type, role).count).to be 1
  end

  context "when switching tabs" do
    let!(:author_workflow) do
      create(:workflow, role_id: role.id, type_id: type.id,
                        old_status_id: statuses[1].id, new_status_id: statuses[2].id,
                        author: true, assignee: false)
    end

    before { visit_workflow_wizard(roles: [role]) }

    it "shows the author matrix when switching to the author tab" do
      expect(page).to have_no_css "#workflow_form_author"

      switch_transition_tab "User is author"

      within "#workflow_form_author" do
        expect(page).to have_field workflow_checkbox(1, 2), checked: true
        expect(page).to have_no_field workflow_checkbox(0, 1)
      end
    end

    # The wizard form advances a step, so saving from the dialog has to go through the
    # matrix's own endpoint instead — otherwise the change is dropped or the user is
    # thrown off the step (see MatrixEditorComponent).
    it "stores pending changes and stays on the step when confirming the save" do
      check workflow_checkbox(1, 0)

      switch_transition_tab "User is author"

      within_dialog "Save changes before continuing?" do
        click_button "Save changes and continue"
      end

      expect(page).to have_css "#workflow_form_author"
      expect(page).to have_current_query_params("step" => "workflows", "role_ids" => [role.id.to_s], "tab" => "author")

      expect_transition(role, 1, 0, exist: true)
    end

    it "keeps the step and discards the change when ignoring" do
      check workflow_checkbox(1, 0)

      switch_transition_tab "User is author"

      within_dialog "Save changes before continuing?" do
        click_button "Ignore changes"
      end

      expect(page).to have_css "#workflow_form_author"
      expect_transition(role, 1, 0, exist: false)
    end
  end

  context "when switching roles" do
    before { visit_workflow_wizard(roles: [role, role2]) }

    it "shows the matrix for the selected role" do
      expect(page).to have_text("2 roles selected")
      expect(page).to have_no_button(role.name)

      click_button "2 roles selected"
      find("[data-item-id='#{role2.id}']").click
      within_test_selector("role-panel") { click_button "Apply" }

      expect(page).to have_no_text("2 roles selected")
      expect(page).to have_button(role.name)
    end
  end

  describe "when another type shares the workflow" do
    let(:source_type) { create(:type) }
    let!(:source_workflow) do
      create(:workflow, role_id: role.id,
                        type_id: source_type.id,
                        old_status_id: statuses[0].id,
                        new_status_id: statuses[1].id,
                        author: false,
                        assignee: false)
    end

    before do
      type.default_variant.update!(workflow: source_type.default_variant.workflow)
      visit_workflow_wizard(roles: [role])
    end

    it "shows the shared transitions but does not let the step change them" do
      expect(page).to have_field(workflow_checkbox(0, 1), checked: true, disabled: true)
      expect(page).to have_no_button "Save"

      within "#workflow-table" do
        expect(page).to have_no_link "Status"
      end
    end
  end
end
