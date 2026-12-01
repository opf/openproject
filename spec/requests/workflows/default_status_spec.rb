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

  it "is chosen when creating a workflow" do
    post workflows_path, params: { workflow: { name: "Release flow", default_status_id: in_progress.id } }

    expect(Workflow.find_by(name: "Release flow").default_status).to eq(in_progress)
  end

  it "is changed when editing a workflow" do
    workflow = create(:named_workflow)

    patch workflow_path(workflow), params: { workflow: { name: workflow.name, default_status_id: in_progress.id } }

    expect(workflow.reload.default_status).to eq(in_progress)
  end

  it "refuses a status that does not exist" do
    workflow = create(:named_workflow, default_status: in_progress)

    patch workflow_path(workflow), params: { workflow: { name: workflow.name, default_status_id: 0 } }, as: :turbo_stream

    expect(response).to have_http_status(:unprocessable_content)
    expect(workflow.reload.default_status).to eq(in_progress)
  end

  it "cannot be cleared" do
    workflow = create(:named_workflow, default_status: in_progress)

    patch workflow_path(workflow), params: { workflow: { name: workflow.name, default_status_id: "" } }, as: :turbo_stream

    expect(response).to have_http_status(:unprocessable_content)
    expect(workflow.reload.default_status).to eq(in_progress)
  end

  it "offers the statuses in their configured order" do
    in_progress.move_to_top

    get edit_dialog_workflow_path(create(:named_workflow)), as: :turbo_stream

    expect(streamed.find_field("Default status").all("option").map(&:text)).to eq(["In progress", "New"])
  end

  it "offers a status flagged read only while read-only statuses are an unavailable Enterprise feature", with_ee: false do
    create(:status, name: "Locked").update_column(:is_readonly, true)

    get edit_dialog_workflow_path(create(:named_workflow)), as: :turbo_stream

    expect(streamed).to have_select("Default status", with_options: ["Locked"])
  end

  it "does not offer a read-only status", with_ee: %i[readonly_work_packages] do
    create(:status, name: "Locked", is_readonly: true)

    get edit_dialog_workflow_path(create(:named_workflow)), as: :turbo_stream

    expect(streamed.find_field("Default status").all("option").map(&:text)).not_to include("Locked")
  end

  it "is offered in the workflow's dialog, preselected" do
    workflow = create(:named_workflow, default_status: in_progress)

    get edit_dialog_workflow_path(workflow), as: :turbo_stream

    expect(streamed).to have_select("Default status", selected: "In progress")
  end

  it "cannot be removed through the matrix's status dialog" do
    workflow = create(:named_workflow, default_status: in_progress)

    get status_dialog_workflow_matrix_path(workflow), as: :turbo_stream

    expect(streamed).to have_text("The default status In progress is always included.")
    offered = JSON.parse(streamed.find("[data-items]", visible: :all)["data-items"]).pluck("name")
    expect(offered).to include("New")
    expect(offered).not_to include("In progress")
  end

  it "is not offered for a form configuration" do
    get edit_dialog_form_configuration_path(create(:form_configuration)), as: :turbo_stream

    expect(streamed).to have_field("Form name")
    expect(streamed).to have_no_select("Default status")
  end
end
