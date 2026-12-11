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

RSpec.describe "Choosing a workflow in the type creation wizard", :js do
  include Workflows::EditHelpers
  include Components::Autocompleter::NgSelectAutocompleteHelpers

  shared_let(:admin) { create(:admin) }
  shared_let(:role) { create(:project_role) }
  shared_let(:status_a) { create(:status, name: "New") }
  shared_let(:status_b) { create(:status, name: "In progress") }

  shared_let(:other_type) { create(:type, name: "Feature", default_status: status_a) }
  shared_let(:existing) { other_type.default_variant.workflow }

  before_all do
    existing.update!(name: "Standard flow", description: "The agreed one")
    create(:workflow, workflow: existing, role:, old_status: status_a, new_status: status_b)
  end

  let(:type) { create(:type, name: "Bug", default_status: status_a) }
  let(:variant) { type.default_variant }
  let(:start_title) { I18n.t("workflows.start.title") }

  current_user { admin }

  def accept_lost_statuses
    within_change_workflow_confirm_dialog { click_on I18n.t(:button_confirm) }
  end

  def visit_step = visit type_creation_wizard_path(type, step: :workflows, role_ids: [role.id])

  def choose_option(name)
    wait_for_turbo_stream { find_test_selector("workflow-choice-#{name}").click }
  end

  def expect_chosen(name)
    expect(page).to have_css("[data-test-selector='workflow-choice-#{name}']:checked", visible: :all)
  end

  def transitions_of(workflow) = workflow.status_transitions.pluck(:old_status_id, :new_status_id)

  def switch_to_existing(name)
    choose_option("existing")

    within_dialog I18n.t("workflows.change.title") do
      select_autocomplete(find_test_selector("change-workflow-select"),
                          query: name,
                          results_selector: "#change-workflow-dialog")
      click_on I18n.t(:button_save)
    end
  end

  it "offers both starting points and rests on reusing one until a workflow is started" do
    visit_step

    expect(page).to have_test_selector("workflow-choice-new")
    expect_chosen("existing")
  end

  it "keeps the picker and the create action out of the matrix, which has them on the tab" do
    visit_step

    within("#workflow-table") do
      expect(page).to have_no_test_selector("workflow-selector")
      expect(page).to have_no_test_selector("workflow-create-new")
    end
  end

  it "keeps the matrix editable while the type has a workflow of its own" do
    visit_step

    within("#workflow-table") do
      expect(page).to have_link(I18n.t("admin.workflows.status_button"))
      expect(page).to have_link(I18n.t(:label_copy_workflow_from_role))
    end
  end

  describe "reusing an existing workflow" do
    it "offers the picker on the active card and assigns what is picked" do
      visit_step

      switch_workflow_to "Standard flow"

      expect(page).to have_test_selector("workflow-selector", text: "Standard flow")
      expect(variant.reload.workflow).to eq(existing)
      expect_chosen("existing")
    end

    it "offers no way to change the transitions another type is already using" do
      visit_step

      switch_workflow_to "Standard flow"

      within("#workflow-table") do
        expect(page).to have_no_link(I18n.t("admin.workflows.status_button"))
        expect(page).to have_no_link(I18n.t(:label_copy_workflow_from_role))
      end
    end

    it "leaves the transitions of the reused workflow alone on the way out" do
      visit_step

      switch_workflow_to "Standard flow"
      expect(page).to have_test_selector("workflow-selector", text: "Standard flow")
      click_on I18n.t(:button_continue)

      expect(page).to have_current_query_params("step" => "project_attributes")
      expect(transitions_of(existing)).to contain_exactly([status_a.id, status_b.id])
    end

    it "says nothing about a successful switch, the step speaks for itself" do
      visit_step

      switch_workflow_to "Standard flow"

      expect(page).to have_test_selector("workflow-selector", text: "Standard flow")
      expect(page).to have_no_text(I18n.t(:notice_successful_update))
    end
  end

  describe "configuring a new workflow" do
    before { variant.update!(workflow: existing) }

    it "marks the card of the workflow it started, and hides the picker with it" do
      visit_step
      choose_option("new")

      within_dialog start_title do
        choose_workflow_start("scratch")
        select "New", from: "Default status"
        click_on I18n.t(:button_continue)
      end

      accept_lost_statuses
      expect(page).to have_current_query_params(
        "step" => "workflows",
        "started_workflow_id" => variant.reload.workflow_id.to_s
      )
      expect_chosen("new")
      expect(page).to have_no_test_selector("workflow-selector")
    end

    it "returns to reusing when the card is clicked back" do
      visit_step
      choose_option("new")

      within_dialog start_title do
        choose_workflow_start("scratch")
        select "New", from: "Default status"
        click_on I18n.t(:button_continue)
      end

      accept_lost_statuses

      switch_to_existing("Standard flow")

      expect_chosen("existing")
      expect(variant.reload.workflow).to eq(existing)
      expect(page).to have_test_selector("workflow-selector", text: "Standard flow")
    end

    it "asks before it returns to a workflow that lacks statuses the started one uses" do
      visit_step
      choose_option("new")

      within_dialog start_title do
        choose_workflow_start("scratch")
        select "New", from: "Default status"
        click_on I18n.t(:button_continue)
      end

      accept_lost_statuses

      expect(page).to have_current_query_params("step" => "workflows", "started_workflow_id" => be_present)
      started = variant.reload.workflow
      create(:status_transition, workflow: started, role:, old_status: status_a, new_status: create(:status, name: "Closed"))

      switch_to_existing("Standard flow")

      within_change_workflow_confirm_dialog do
        expect(page).to have_text("Use a different workflow for Bug?")
        within_test_selector("change-workflow-missing-statuses") do
          expect(page).to have_text("Closed")
        end
        click_on I18n.t(:button_confirm)
      end

      expect_chosen("existing")
      expect(variant.reload.workflow).to eq(existing)
    end

    it "asks before a blank start drops the transitions the type already uses" do
      visit_step
      choose_option("new")

      within_dialog start_title do
        choose_workflow_start("scratch")
        select "New", from: "Default status"
        click_on I18n.t(:button_continue)
      end

      within_change_workflow_confirm_dialog do
        expect(page).to have_text("Use a different workflow for Bug?")
        expect(page).to have_text("The new workflow has no transitions. All status transitions of Bug will be removed.")
        click_on I18n.t(:button_cancel)
      end

      expect(variant.reload.workflow).to eq(existing)
    end

    it "starts from scratch without asking for a name yet" do
      visit_step
      choose_option("new")

      within_dialog start_title do
        choose_workflow_start("scratch")
        select "New", from: "Default status"
        click_on I18n.t(:button_continue)
      end

      accept_lost_statuses

      expect(page).to have_current_query_params("step" => "workflows", "started_workflow_id" => be_present)

      started = variant.reload.workflow
      expect(started).not_to eq(existing)
      expect(transitions_of(started)).to be_empty
    end

    it "copies the transitions of the workflow it was told to start from" do
      visit_step
      choose_option("new")

      within_dialog start_title do
        select_autocomplete(find_test_selector("workflow-copy-source"),
                            query: "Standard",
                            results_selector: "#workflow-dialog")
        click_on I18n.t(:button_continue)
      end

      expect(page).to have_current_query_params("step" => "workflows", "started_workflow_id" => be_present)

      started = variant.reload.workflow
      expect(started).not_to eq(existing)
      expect(transitions_of(started)).to contain_exactly([status_a.id, status_b.id])
    end

    it "asks before copying a workflow that lacks a status the current one uses" do
      thin = create(:named_workflow, name: "Thin flow")
      create(:status_transition, workflow: thin, role:, old_status: status_a, new_status: status_b)
      create(:status_transition, workflow: existing, role:, old_status: status_b, new_status: create(:status, name: "Closed"))

      visit_step
      choose_option("new")

      within_dialog start_title do
        select_autocomplete(find_test_selector("workflow-copy-source"),
                            query: "Thin",
                            results_selector: "#workflow-dialog")
        click_on I18n.t(:button_continue)
      end

      within_change_workflow_confirm_dialog do
        expect(page).to have_text("Thin flow")
        within_test_selector("change-workflow-missing-statuses") { expect(page).to have_text("Closed") }
        click_on I18n.t(:button_confirm)
      end

      expect(page).to have_current_query_params("step" => "workflows", "started_workflow_id" => be_present)
      started = variant.reload.workflow
      expect(started).not_to eq(existing)
      expect(transitions_of(started)).to contain_exactly([status_a.id, status_b.id])
    end

    it "offers the source only while the copy option is selected, and the default status otherwise" do
      visit_step
      choose_option("new")

      within_dialog start_title do
        expect(page).to have_test_selector("workflow-copy-source")
        expect(page).to have_no_field("Default status")

        choose_workflow_start("scratch")
        expect(page).to have_no_test_selector("workflow-copy-source")
        expect(page).to have_select("Default status", selected: "Please select")

        choose_workflow_start("copy")
        expect(page).to have_test_selector("workflow-copy-source")
        expect(page).to have_no_field("Default status")
      end
    end

    it "asks again for the default status of a blank workflow when none was chosen" do
      visit_step
      choose_option("new")

      within_dialog start_title do
        choose_workflow_start("scratch")
        click_on I18n.t(:button_continue)

        expect(page).to have_text("Select the status new work packages start in.")
      end

      expect(variant.reload.workflow).to eq(existing)
    end

    it "puts the selection back when the dialog is dismissed" do
      visit_step
      expect_chosen("existing")

      choose_option("new")
      within_dialog(start_title) { click_on I18n.t(:button_cancel) }

      expect_chosen("existing")
      expect(variant.reload.workflow).to eq(existing)
    end
  end
end
