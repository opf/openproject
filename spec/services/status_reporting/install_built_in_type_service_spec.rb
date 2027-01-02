# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe StatusReporting::InstallBuiltInTypeService do
  let(:initial_status) { create(:default_status, name: "New") }
  let!(:project_admin) { create(:project_role, permissions: %i[edit_work_packages]) }
  let!(:editor) { create(:project_role, permissions: %i[edit_work_packages]) }
  let(:service) { described_class.new(project_admin:) }

  before { initial_status }

  it "installs the protected type and lets an editor advance and a project admin reopen a report" do
    type = service.call
    workflow = type.default_variant.workflow
    draft, ready, sent = StatusReporting::Workflow.then { |states| [states.draft, states.ready, states.sent] }

    expect(type).to eq(Type.status_report)
    expect(type.default_variant.pdf_export_templates.find("status_report").enabled).to be(true)
    expect(type.default_variant.form_configuration.form_attributes.active).to exist(attribute_key: "reporter")
    expect(service.call).to eq(type)
    expect(workflow.status_transitions.where(role: editor).pluck(:old_status_id, :new_status_id)).to contain_exactly(
      [initial_status.id, draft.id],
      [draft.id, ready.id],
      [ready.id, sent.id]
    )
    expect(workflow.status_transitions).to exist(role: project_admin, old_status: sent, new_status: draft)
    expect(type.update(name: "Other type")).to be(false)
    expect(type.reload.destroy).to be(false)
    expect(Type.find(type.id).name).to eq("Status Report")
  end

  it "adopts a configured report type in place and preserves its custom reporting values" do
    type = create(:type, name: "Status report")
    project = create(:project, types: [type], enabled_module_names: ["work_package_tracking"])
    reporter = create(:user, member_with_permissions: { project => [:view_work_packages] })
    reporter_field = create(:work_package_custom_field, field_format: "user", is_for_all: true)
    revision_field = create(:work_package_custom_field, field_format: "int", is_for_all: true)
    variant = type.default_variant
    configure_report(variant, reporter_field, revision_field)
    custom_values = { reporter_field.id => reporter.id, revision_field.id => 4 }
    report = create(:work_package, project:, type:, custom_values:)
    journals = report.journals.pluck(:id)

    expect(service.call).to eq(type)
    expect(type.reload).to be_status_report
    expect(report.reload.reporter).to eq(reporter)
    expect(report.typed_custom_value_for(revision_field)).to eq(4)
    expect(report.journals.pluck(:id)).to eq(journals)
    expect(project.reload.enabled_module_names).to include("status_reporting")
  end

  it "keeps a shared form layout intact while showing the native reporter only on the built-in type" do
    report_type = create(:type, name: "Status report")
    ordinary_type = create(:type)
    reporter_field = create(:work_package_custom_field, field_format: "user", is_for_all: true)
    revision_field = create(:work_package_custom_field, field_format: "int", is_for_all: true)
    form = report_type.default_variant.form_configuration
    configure_report(report_type.default_variant, reporter_field, revision_field)
    ordinary_type.default_variant.update!(form_configuration: form)

    service.call

    report_variant = report_type.reload.default_variant
    ordinary_variant = ordinary_type.reload.default_variant
    expect(report_variant.form_configuration).to eq(ordinary_variant.form_configuration)
    expect(attribute_keys(report_variant)).to include("reporter")
    expect(attribute_keys(report_variant)).not_to include(reporter_field.attribute_name, revision_field.attribute_name)
    expect(attribute_keys(ordinary_variant)).to include(reporter_field.attribute_name, revision_field.attribute_name)
    expect(attribute_keys(ordinary_variant)).not_to include("reporter")
  end

  it "preserves a homonymous type without status reporting enabled" do
    ordinary_type = create(:type, name: "Status Report")

    expect(service.call).to be_nil
    expect(ordinary_type.reload).not_to be_status_report
    expect(StatusReporting::Workflow.sent).to be_nil
  end

  def configure_report(variant, reporter_field, revision_field)
    reporting_fields = [reporter_field.attribute_name, revision_field.attribute_name]
    variant.attribute_groups = variant.default_attribute_groups + [["Reporting", reporting_fields]]
    variant.pdf_export_templates.toggle("status_report")
    variant.pdf_export_templates.update_settings(
      "status_report",
      reporter_custom_field_id: reporter_field.id,
      revision_custom_field_id: revision_field.id
    )
    variant.save!
  end

  def attribute_keys(variant) = variant.attribute_groups.grep(Type::AttributeGroup).flat_map(&:attributes)
end
