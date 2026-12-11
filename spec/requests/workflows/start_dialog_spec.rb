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

RSpec.describe "Choosing where a new workflow starts", :skip_csrf, type: :rails_request do
  shared_let(:admin) { create(:admin) }
  shared_let(:role) { create(:project_role) }
  shared_let(:status_a) { create(:status) }
  shared_let(:status_b) { create(:status) }

  shared_let(:type) { create(:type, name: "Bug", default_status: status_a) }
  shared_let(:source) { create(:named_workflow, name: "Standard flow", default_status: status_a) }

  before_all do
    create(:workflow, workflow: source, role:, old_status: status_a, new_status: status_b)
  end

  before { login_as admin }

  let(:turbo) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:step_url) { type_creation_wizard_path(type_id: type.id, step: :workflows) }

  def streamed = Capybara.string(response.body[%r{<template>(.*)</template>}m, 1].to_s)

  def transitions_of(workflow) = workflow.status_transitions.pluck(:old_status_id, :new_status_id)

  def same_as_type = I18n.t("workflows.selector.same_as_type")

  # The autocompleter carries its options as JSON rather than as option elements.
  def copy_source_labels
    items = streamed.find("[data-test-selector='workflow-copy-source']", visible: :all)["data-items"]
    JSON.parse(items).pluck("name")
  end

  describe "the starting point dialog" do
    it "offers a copy and a blank start, with the source to copy from" do
      get start_dialog_type_workflow_path(type_id: type.id, back_url: step_url), headers: turbo

      expect(response).to have_http_status(:ok)
      expect(streamed).to have_css("[data-test-selector='workflow-start-copy']", visible: :all)
      expect(streamed).to have_css("[data-test-selector='workflow-start-scratch']", visible: :all)
      expect(streamed).to have_css("[data-test-selector='workflow-copy-source']", visible: :all)
    end

    it "submits to the wizard's own action, which names the workflow later" do
      get start_dialog_type_workflow_path(type_id: type.id, back_url: step_url), headers: turbo

      expect(streamed).to have_css("form[action^='#{start_type_workflow_path(type_id: type.id)}']", visible: :all)
    end

    it "marks the workflow the type uses when a variant is the one starting" do
      variant = create(:type_variant, type:, variant_name: "Mobile")

      get start_dialog_type_variant_workflow_path(type_id: type.id, variant_id: variant.id), headers: turbo

      expect(copy_source_labels)
        .to include("#{type.default_variant.workflow.name} #{same_as_type}")
    end

    it "marks nothing when the type itself is starting" do
      get start_dialog_type_workflow_path(type_id: type.id), headers: turbo

      expect(copy_source_labels).not_to include(a_string_including(same_as_type))
    end

    it "submits to the naming step everywhere else" do
      get configure_dialog_type_workflow_path(type_id: type.id), headers: turbo

      expect(streamed).to have_css("form[action^='#{configure_type_workflow_path(type_id: type.id)}']", visible: :all)
    end

    it "asks the wizard for the default status of a blank workflow, preselecting none" do
      get start_dialog_type_workflow_path(type_id: type.id, back_url: step_url), headers: turbo

      expect(streamed).to have_select("Default status", selected: [], with_options: ["Please select"], visible: :all)
    end

    it "leaves the default status to the naming step everywhere else" do
      get configure_dialog_type_workflow_path(type_id: type.id), headers: turbo

      expect(streamed).to have_no_field("Default status", visible: :all)
    end
  end

  describe "starting from the wizard" do
    subject(:assigned) { type.default_variant.reload.workflow }

    def start(params)
      post start_type_workflow_path(type_id: type.id, back_url: step_url), params:, headers: turbo
    end

    it "names the workflow after the type and returns to the step" do
      expect { start(start: "scratch", default_status_id: status_a.id) }.to change(Workflow, :count).by(1)

      expect(response).to redirect_to(%r{/creation_wizard\?started_workflow_id=#{assigned.id}&step=workflows})
      expect(assigned.name).to eq("Bug workflow (2)")
      expect(transitions_of(assigned)).to be_empty
    end

    it "marks the workflow it started, so the step knows which card to select" do
      start(start: "scratch", default_status_id: status_a.id)

      get response.location

      expect(response.body).to have_css("[data-test-selector='workflow-choice-new'][checked]", visible: :all)
      expect(response.body).to have_no_css("[data-test-selector='workflow-choice-existing'][checked]", visible: :all)
    end

    it "rests on reusing once the step is opened without that mark" do
      start(start: "scratch", default_status_id: status_a.id)

      get step_url

      expect(response.body).to have_css("[data-test-selector='workflow-choice-existing'][checked]", visible: :all)
    end

    it "copies the transitions of the workflow it was told to start from" do
      start(start: "copy", copy_from_id: source.id)

      expect(transitions_of(assigned)).to contain_exactly([status_a.id, status_b.id])
    end

    it "gives a blank workflow the chosen default status" do
      start(start: "scratch", default_status_id: status_b.id, confirmed: "true")

      expect(assigned.default_status).to eq(status_b)
    end

    it "asks again rather than creating anything when a blank workflow has no default status" do
      original = assigned

      expect { start(start: "scratch") }.not_to change(Workflow, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(streamed).to have_text("Select the status new work packages start in.")
      expect(type.default_variant.reload.workflow).to eq(original)
    end

    it "keeps the source out of it when starting from scratch" do
      start(start: "scratch", default_status_id: status_a.id, copy_from_id: source.id)

      expect(transitions_of(assigned)).to be_empty
    end

    it "starts from scratch without asking when the workflow in use only has the default status the new one starts in too" do
      type.default_variant.workflow.update!(default_status: status_a)

      expect { start(start: "scratch", default_status_id: status_a.id) }.to change(Workflow, :count).by(1)

      expect(assigned.default_status).to eq(status_a)
    end

    it "asks again rather than creating anything when the source is missing" do
      original = assigned

      expect { start(start: "copy") }.not_to change(Workflow, :count)

      expect(response).to have_http_status(:unprocessable_content)
      expect(streamed).to have_text(I18n.t("workflows.start.copy.missing"))
      expect(type.default_variant.reload.workflow).to eq(original)
    end

    describe "when the workflow in use would lose statuses" do
      let(:closed) { create(:status, name: "Closed") }

      before do
        create(:status_transition,
               workflow: type.default_variant.workflow,
               role:,
               old_status: status_b,
               new_status: closed)
      end

      it "asks before starting from scratch, and creates nothing yet" do
        expect { start(start: "scratch", default_status_id: status_a.id) }.not_to change(Workflow, :count)

        expect(response).to have_http_status(:ok)
        expect(response.body).to have_turbo_stream(action: "closeDialog", target: "workflow-dialog")
        expect(streamed).to have_text(I18n.t("workflows.change.confirm.description_blank", type: "Bug"))
        expect(streamed).to have_css("input[name='start'][value='scratch']", visible: :all)
        expect(streamed).to have_css("input[name='default_status_id'][value='#{status_a.id}']", visible: :all)
        expect(streamed).to have_css("input[name='confirmed'][value='true']", visible: :all)
      end

      it "starts from scratch once that loss is confirmed" do
        expect { start(start: "scratch", default_status_id: status_a.id, confirmed: "true") }.to change(Workflow, :count).by(1)

        expect(response).to redirect_to(%r{/creation_wizard\?started_workflow_id=#{assigned.id}&step=workflows})
        expect(transitions_of(assigned)).to be_empty
      end

      it "asks before copying a workflow that lacks a status" do
        expect { start(start: "copy", copy_from_id: source.id) }.not_to change(Workflow, :count)

        expect(streamed).to have_text("Closed")
        expect(streamed).to have_text("Standard flow")
        expect(streamed).to have_css("input[name='copy_from_id'][value='#{source.id}']", visible: :all)
      end

      it "copies once that loss is confirmed" do
        start(start: "copy", copy_from_id: source.id, confirmed: "true")

        expect(transitions_of(assigned)).to contain_exactly([status_a.id, status_b.id])
      end
    end
  end

  describe "starting from a tab or the index" do
    it "carries the chosen source into the dialog that names the workflow" do
      post configure_type_workflow_path(type_id: type.id),
           params: { start: "copy", copy_from_id: source.id }, headers: turbo

      expect(streamed).to have_css("input[name='workflow[copy_from_id]'][value='#{source.id}']", visible: :all)
      expect(streamed).to have_no_css("[data-test-selector='workflow-copy-from']", visible: :all)
    end

    it "carries no source when starting from scratch, and still does not ask for one" do
      post configure_type_workflow_path(type_id: type.id), params: { start: "scratch" }, headers: turbo

      expect(streamed).to have_no_field("workflow[copy_from_id]", type: :hidden)
      expect(streamed).to have_no_css("[data-test-selector='workflow-copy-from']",
                                      visible: :all)
    end

    it "names a blank workflow without counting the status the workflow in use starts in, as the name dialog asks for one" do
      post configure_type_workflow_path(type_id: type.id), params: { start: "scratch" }, headers: turbo

      expect(streamed).to have_no_text(I18n.t("workflows.change.confirm.description_blank", type: "Bug"))
      expect(streamed).to have_field("Default status")
    end

    it "asks before naming a blank workflow that would drop statuses, then opens the name dialog once confirmed" do
      create(:status_transition,
             workflow: type.default_variant.workflow,
             role:,
             old_status: status_a,
             new_status: status_b)

      expect do
        post configure_type_workflow_path(type_id: type.id), params: { start: "scratch" }, headers: turbo
      end.not_to change(Workflow, :count)

      expect(streamed).to have_text(I18n.t("workflows.change.confirm.description_blank", type: "Bug"))
      expect(response.body).to have_turbo_stream(action: "closeDialog", target: "workflow-dialog")

      post configure_type_workflow_path(type_id: type.id),
           params: { start: "scratch", confirmed: "true" }, headers: turbo

      expect(response.body).to have_turbo_stream(action: "closeDialog", target: "change-workflow-confirm-dialog")
      expect(streamed).to have_field("Workflow name")
    end

    it "asks before naming a copy that lacks a status, then carries the source once confirmed" do
      closed = create(:status, name: "Closed")
      create(:status_transition,
             workflow: type.default_variant.workflow,
             role:,
             old_status: status_b,
             new_status: closed)

      post configure_type_workflow_path(type_id: type.id),
           params: { start: "copy", copy_from_id: source.id }, headers: turbo

      expect(streamed).to have_text("Closed")

      post configure_type_workflow_path(type_id: type.id),
           params: { start: "copy", copy_from_id: source.id, confirmed: "true" }, headers: turbo

      expect(streamed).to have_css("input[name='workflow[copy_from_id]'][value='#{source.id}']", visible: :all)
    end

    it "offers the same pair on the workflows index, where no variant is involved" do
      get configure_dialog_workflows_path, headers: turbo
      expect(streamed).to have_css("[data-test-selector='workflow-start-copy']", visible: :all)

      post configure_workflows_path, params: { start: "copy", copy_from_id: source.id }, headers: turbo

      expect(streamed).to have_css("input[name='workflow[copy_from_id]'][value='#{source.id}']", visible: :all)
    end
  end
end
