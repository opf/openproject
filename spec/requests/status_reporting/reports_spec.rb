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
  let!(:report_type) { Type.status_report || create(:type, name: Type::STATUS_REPORT_NAME, system_key: Type::STATUS_REPORT_KEY) }
  let(:project) { create(:project, enabled_module_names: %w[work_package_tracking]) }

  current_user do
    create(:user, member_with_permissions: { project => %i[view_project view_work_packages select_project_modules] })
  end

  def configure_modules(*modules)
    Projects::EnabledModulesService.new(user: current_user, model: project)
      .call(enabled_modules: modules)
  end

  def report_table
    Capybara.string(response.body).find('[role="table"][id="status-reports-table"]')
  end

  def enable_reporting
    configure_modules("work_package_tracking", "status_reporting")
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

  it "installs the built-in type and renders the project list at its own route",
     :aggregate_failures do
    expect(project.project_types).not_to exist(type: report_type)
    expect(enable_reporting).to be_success
    expect(project.reload.project_types.find_by(type: report_type)&.variant).to eq(report_type.default_variant)

    get project_status_reporting_path(project)

    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_heading("Status Reporting")
    expect(page).to have_no_link("Status Report", href: %r{/work_packages/new})
  end

  it "preserves the assigned type when the module is disabled", :aggregate_failures do
    enable_reporting
    configure_modules("work_package_tracking")

    expect(project.reload.project_types).to exist(type: report_type)
    get project_status_reporting_path(project)

    expect(response).to have_http_status(:not_found)
  end

  it "shows the current project's reports and sorts by period end with undated reports last", :aggregate_failures do
    enable_reporting
    older_report = create(:work_package, project:, type: report_type, due_date: Date.new(2026, 11, 30))
    recent_report = create(:work_package, project:, type: report_type, due_date: Date.new(2026, 12, 31))
    matching_report = create(:work_package, project:, type: report_type, due_date: recent_report.due_date)
    undated_report = create(:work_package, project:, type: report_type, due_date: nil)
    ordinary_work_package = create(:work_package, project:, type: create(:type), due_date: recent_report.due_date)
    other_project = create(:project,
                           parent: project,
                           types: [report_type],
                           member_with_permissions: { current_user => %i[view_project view_work_packages] })
    other_report = create(:work_package, project: other_project, type: report_type)

    get project_status_reporting_path(project)

    expect(response).to have_http_status(:ok)
    table = report_table
    expect(table.all('[role="columnheader"][aria-colindex]').map(&:text)).to eq(%w[Subject Status Date])
    expect(table.all('[role="rowheader"] a').pluck(:href)).to eq(
      [matching_report, recent_report, older_report, undated_report].map { |report| work_package_path(report) }
    )
    expect(table).to have_no_link(ordinary_work_package.subject)
    expect(table).to have_no_link(other_report.subject)
  end

  it "shows the start and end of the reporting period", :aggregate_failures do
    enable_reporting
    report = create(:work_package,
                    project:,
                    type: report_type,
                    start_date: Date.new(2026, 12, 1),
                    due_date: Date.new(2026, 12, 31))

    get project_status_reporting_path(project)

    date_row = report_table.find('[role="row"]', text: report.subject)
    [report.start_date, report.due_date].each do |date|
      expect(date_row).to have_text(ApplicationController.helpers.format_date(date))
    end
  end

  it "combines the status and reporter quick filters", :aggregate_failures do
    enable_reporting
    matching_report = create(:work_package, project:, type: report_type, reporter: current_user)
    wrong_reporter = create(:work_package,
                            project:,
                            type: report_type,
                            status: matching_report.status,
                            reporter: create(:user))
    wrong_status = create(:work_package, project:, type: report_type, reporter: current_user, status: create(:status))
    filters = [
      { status_id: { operator: "=", values: [matching_report.status_id.to_s] } },
      { reporter_id: { operator: "=", values: [current_user.id.to_s] } }
    ]

    get project_status_reporting_path(project), params: { filters: filters.to_json }

    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_css('button[data-test-selector="quick-filter-select-panel-button"]', text: "Status")
    expect(page).to have_css('button[data-test-selector="quick-filter-select-panel-button"]', text: "Reporter")
    expect(report_table).to have_link(matching_report.subject)
    expect(report_table).to have_no_link(wrong_reporter.subject)
    expect(report_table).to have_no_link(wrong_status.subject)
  end

  context "with permission to add work packages" do
    current_user do
      create(:user, member_with_permissions: {
               project => %i[view_project view_work_packages add_work_packages select_project_modules]
             })
    end

    it "opens the normal form with the project and status report type preselected" do
      enable_reporting
      get project_status_reporting_path(project)

      expect(Capybara.string(response.body)).to have_link(
        "Status Report",
        href: "/projects/#{project.identifier}/work_packages/new?type=#{report_type.id}"
      )
    end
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
      expect(enable_reporting).to be_success

      get project_status_reporting_path(project)

      expect(response).to have_http_status(:forbidden)
    end
  end
end
