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

RSpec.describe "A workflow's default status", :skip_csrf, type: :rails_request do
  shared_let(:admin) { create(:admin) }
  shared_let(:global_default) { create(:default_status, name: "New") }
  shared_let(:in_progress) { create(:status, name: "In progress") }

  before { login_as admin }

  def streamed = Capybara.string(response.body[%r{<template>(.*)</template>}m, 1].to_s)

  describe "POST /workflows" do
    subject(:create_workflow) { post workflows_path, params: { workflow: workflow_params } }

    def created_default = Workflow.find_by(name: "Release flow")&.default_status

    context "with a chosen default status" do
      let(:workflow_params) { { name: "Release flow", default_status_id: in_progress.id } }

      it "keeps it" do
        expect { create_workflow }.to change { created_default }.from(nil).to(in_progress)
      end
    end

    context "when copying a workflow without choosing one" do
      let(:source) { create(:named_workflow, default_status: in_progress) }
      let(:workflow_params) { { name: "Release flow", copy_from_id: source.id } }

      it "takes the source's" do
        expect { create_workflow }.to change { created_default }.from(nil).to(in_progress)
      end
    end
  end

  describe "PATCH /workflows/:id" do
    subject(:update_workflow) do
      patch workflow_path(workflow), params: { workflow: { name: workflow.name, default_status_id: } }, as: :turbo_stream
    end

    let(:workflow) { create(:named_workflow, default_status: global_default) }

    context "with another status" do
      let(:default_status_id) { in_progress.id }

      it "changes it" do
        expect { update_workflow }.to change { workflow.reload.default_status }.from(global_default).to(in_progress)
      end
    end

    context "with a status that does not exist" do
      let(:default_status_id) { 0 }

      it "refuses it" do
        expect { update_workflow }.not_to change { workflow.reload.default_status }.from(global_default)
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "with a blank status" do
      let(:default_status_id) { "" }

      it "refuses to clear it" do
        expect { update_workflow }.not_to change { workflow.reload.default_status }.from(global_default)
        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  describe "GET /workflows/new" do
    it "preselects no default status" do
      get new_workflow_path, as: :turbo_stream

      expect(streamed).to have_select("Default status", selected: [], with_options: ["Please select"])
    end
  end

  describe "GET /workflows/:id/edit_dialog" do
    subject(:dialog) do
      get edit_dialog_workflow_path(workflow), as: :turbo_stream
      streamed
    end

    let(:workflow) { create(:named_workflow, default_status: in_progress) }

    def offered = dialog.find_field("Default status").all("option").map(&:text)

    it "offers it, preselected" do
      expect(dialog).to have_select("Default status", selected: "In progress")
    end

    it "pairs its label with the icon that marks it in the transitions" do
      select = dialog.find_field("Default status")
      label = dialog.find("label[for='#{select[:id]}']")

      expect(label).to have_css("svg.octicon-home[aria-hidden='true']")
    end

    it "explains it in a plain caption" do
      caption_id = dialog.find_field("Default status")["aria-describedby"].split.find { it.start_with?("caption-") }

      caption = dialog.find(:id, caption_id)

      expect(caption).to have_text("New work packages start in this status. It is always part of the workflow.",
                                   exact: true, normalize_ws: true)
    end

    context "with statuses ordered differently than they were created" do
      before { in_progress.move_to_top }

      it "offers the statuses in their configured order" do
        expect(offered).to eq(["In progress", "New"])
      end
    end

    context "with a read-only status", with_ee: %i[readonly_work_packages] do
      before { create(:status, name: "Locked", is_readonly: true) }

      it "does not offer it" do
        expect(offered).not_to include("Locked")
      end
    end

    context "with a status flagged read only while read-only statuses are an unavailable Enterprise feature",
            with_ee: false do
      before { create(:status, name: "Locked").update_column(:is_readonly, true) }

      it "offers it" do
        expect(offered).to include("Locked")
      end
    end
  end

  describe "GET /workflows/:id/matrix/status_dialog" do
    subject(:dialog) do
      get status_dialog_workflow_matrix_path(workflow), as: :turbo_stream
      streamed
    end

    let(:workflow) { create(:named_workflow, default_status: in_progress) }

    def offered = JSON.parse(dialog.find("[data-items]", visible: :all)["data-items"]).pluck("name")

    it "says it is always included" do
      expect(dialog).to have_text("The default status 'In progress' is always included.")
    end

    it "does not offer to remove it" do
      expect(offered).to include("New")
      expect(offered).not_to include("In progress")
    end
  end

  describe "POST /workflows/configure" do
    subject(:dialog) do
      post configure_workflows_path, params: { start: "copy", copy_from_id: source.id }, as: :turbo_stream
      streamed
    end

    let(:source) { create(:named_workflow, default_status: in_progress) }

    it "preselects the source's when copying" do
      expect(dialog).to have_select("Default status", selected: "In progress")
    end
  end

  describe "POST /types/:type_id/workflow/configure" do
    subject(:dialog) do
      post configure_type_workflow_path(type_id: create(:type).id),
           params: { start: "copy", copy_from_id: source.id, confirmed: "true" }, as: :turbo_stream
      streamed
    end

    let(:source) { create(:named_workflow, default_status: in_progress) }

    it "preselects the source's when copying" do
      expect(dialog).to have_select("Default status", selected: "In progress")
    end
  end

  describe "GET /form_configurations/:id/edit_dialog" do
    subject(:dialog) do
      get edit_dialog_form_configuration_path(create(:form_configuration)), as: :turbo_stream
      streamed
    end

    it "does not offer a default status" do
      expect(dialog).to have_field("Form name")
      expect(dialog).to have_no_select("Default status")
    end
  end
end
