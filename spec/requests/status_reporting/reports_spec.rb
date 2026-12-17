# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe "Project Status Reporting", :skip_csrf, type: :rails_request do
  include API::V3::Utilities::PathHelper

  let!(:report_type) { Type.status_report || create(:type, name: Type::STATUS_REPORT_NAME, system_key: Type::STATUS_REPORT_KEY) }
  let(:project) { create(:project, enabled_module_names: %w[work_package_tracking]) }

  current_user do
    create(:user, member_with_permissions: { project => %i[view_project view_work_packages select_project_modules] })
  end

  def configure_modules(*modules)
    Projects::EnabledModulesService.new(user: current_user, model: project)
      .call(enabled_modules: modules)
  end

  it "can be enabled in the project settings and appears in project navigation", :aggregate_failures do
    settings_path = project_settings_modules_path(project)
    reports_path = project_status_reporting_path(project)
    get settings_path

    expect(Capybara.string(response.body)).to have_unchecked_field("Status Reporting")
    expect(Capybara.string(response.body)).to have_no_link("Status Reporting", href: reports_path)

    patch settings_path, params: { project: { enabled_module_names: %w[work_package_tracking status_reporting] } }
    expect(response).to redirect_to(settings_path)
    follow_redirect!

    expect(Capybara.string(response.body)).to have_checked_field("Status Reporting")

    get project_work_packages_path(project)

    expect(Capybara.string(response.body)).to have_link("Status Reporting", href: reports_path, visible: :all)
  end

  it "installs the built-in type and opens a project-only list of reports with the most recent period first",
     :aggregate_failures do
    expect(project.project_types).not_to exist(type: report_type)
    expect(configure_modules("work_package_tracking", "status_reporting")).to be_success
    expect(project.reload.project_types.find_by(type: report_type)&.variant).to eq(report_type.default_variant)

    get project_status_reporting_path(project)

    expect(response).to redirect_to(
      project_work_packages_path(project, query_props: {
        f: [{ n: "type", o: "=", v: [report_type.id.to_s] }],
        t: "dueDate:desc,id:desc",
        is: false
      }.to_json)
    )
  end

  it "preserves the assigned type when the module is disabled", :aggregate_failures do
    configure_modules("work_package_tracking", "status_reporting")
    configure_modules("work_package_tracking")

    expect(project.reload.project_types).to exist(type: report_type)
    get project_status_reporting_path(project)

    expect(response).to have_http_status(:not_found)
  end

  it "returns reports in descending period order through the standard work package query API", :aggregate_failures do
    configure_modules("work_package_tracking", "status_reporting")
    older_report = create(:work_package, project:, type: report_type, due_date: Date.new(2026, 11, 30))
    recent_report = create(:work_package, project:, type: report_type, due_date: Date.new(2026, 12, 31))
    matching_report = create(:work_package, project:, type: report_type, due_date: recent_report.due_date)
    undated_report = create(:work_package, project:, type: report_type, due_date: nil)
    create(:work_package, project:, type: create(:type), due_date: recent_report.due_date)

    get project_status_reporting_path(project)
    query = JSON.parse(Rack::Utils.parse_query(URI(response.location).query).fetch("query_props"))
    filter = query.fetch("f").first
    get api_v3_paths.query_workspace_default(project.id), params: {
      filters: [{ filter.fetch("n") => { operator: filter.fetch("o"), values: filter.fetch("v") } }].to_json,
      sortBy: query.fetch("t").split(",").map { |sort| sort.split(":") }.to_json,
      includeSubprojects: query.fetch("is")
    }

    expect(response).to have_http_status(:ok)
    # Rails does not parse the API's application/hal+json content type.
    result = JSON.parse(response.body).dig("_embedded", "results", "_embedded", "elements") # rubocop:disable Rails/ResponseParsedBody
    expect(result.pluck("id")).to eq([matching_report.id, recent_report.id, older_report.id, undated_report.id])
  end

  it "requires the Work Packages module", :aggregate_failures do
    expect(configure_modules("status_reporting")).to be_failure
    expect(project.reload).not_to be_module_enabled(:status_reporting)
    expect(project.project_types).not_to exist(type: report_type)
  end

  context "without permission to view work packages" do
    current_user do
      create(:user, member_with_permissions: { project => %i[view_project select_project_modules] })
    end

    it "denies access", :aggregate_failures do
      expect(configure_modules("work_package_tracking", "status_reporting")).to be_success

      get project_status_reporting_path(project)

      expect(response).to have_http_status(:forbidden)
    end
  end
end
