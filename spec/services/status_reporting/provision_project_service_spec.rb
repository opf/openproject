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

require "rails_helper"

RSpec.describe StatusReporting::ProvisionProjectService do
  let(:user) { create(:admin) }
  let(:source) do
    create(:project, description: "Build the community center", status_code: "on_track", progress_percent: 28,
                     enabled_module_names: ["work_package_tracking"])
  end
  let(:target_identifier) { WorkPackagesIdentifierMode.identifier(semantic: "TARGET", classic: "status-reporting-target") }
  let(:document) do
    StatusReporting::ProjectConfiguration.new(source, current_user: user).export.deep_stringify_keys.tap do |payload|
      payload.fetch("project")["identifier"] = target_identifier
    end
  end

  def provision(payload = document, actor: user)
    described_class.new(user: actor).call(payload:)
  end

  it "creates a project with the source configuration and links it to the existing global definitions", :aggregate_failures do
    field = create(:project_custom_field)
    type = create(:type)
    source.project_custom_fields << field
    source.project_types.create!(type:, variant: type.default_variant)

    result = provision

    expect(result).to be_success
    expect(result.result).to have_attributes(
      identifier: target_identifier,
      description: source.description,
      status_code: "on_track",
      progress_percent: 28,
      enabled_module_names: ["work_package_tracking"],
      project_custom_field_ids: [field.id]
    )
    expect(result.result.project_types.find_by!(type:).variant).to eq(type.default_variant)
  end

  it "creates the child under the existing target parent", :aggregate_failures do
    source.update!(parent: create(:project))

    result = provision

    expect(result).to be_success
    expect(result.result.parent).to eq(source.parent)
  end

  def with_milestone_table(variant)
    source.project_types.create!(type: variant.type, variant:)
    query = create(:query, project: source, user:)
    query.add_filter("type_id", "=", [variant.type_id.to_s])
    query.save!
    variant.attribute_groups = variant.attribute_groups + [["Milestones", [:"query_#{query.id}"]]]
  end

  it "resolves the target's local revision and reporter fields for a project-owned variant", :aggregate_failures do
    type = create(:type, allow_project_variants: true)
    variant = create(:project_owned_type_variant, type:, project: source)
    field = create(:work_package_custom_field, field_format: "int", name: "Report revision")
    reporter = create(:work_package_custom_field, field_format: "user", name: "Report reporter")
    variant.custom_fields = [field, reporter]
    with_milestone_table(variant)
    variant.pdf_export_templates.toggle("status_report")
    variant.pdf_export_templates.update_settings("status_report",
                                                 revision_custom_field_id: field.id,
                                                 reporter_custom_field_id: reporter.id)
    variant.save!

    result = provision

    expect(result).to be_success
    target_variant = result.result.project_types.find_by!(type:).variant
    expect(target_variant).not_to eq(variant)
    expect(target_variant).to have_attributes(project: result.result, variant_name: variant.variant_name,
                                              workflow: variant.workflow, form_configuration: variant.form_configuration)
    exported_variant = document.dig("project", "types").find { |definition| definition["type"] == type.name }
    table = exported_variant.fetch("tables").find { |definition| definition["name"] == "Milestones" }
    expect(table.fetch("filters")).to include({ "name" => "type_id", "operator" => "=", "values" => [type.name] })
    expect(target_variant.pdf_export_templates.find("status_report")).to have_attributes(enabled: true)
    expect(target_variant.pdf_export_templates.settings_for("status_report")).to include(
      revision_custom_field_id: field.id,
      reporter_custom_field_id: reporter.id
    )
  end

  it "leaves an existing correctly configured project in place during a retry", :aggregate_failures do
    first = provision
    expect(first).to be_success

    expect { provision }.not_to change(Project, :count)
    expect(provision.result).to eq(first.result)
  end

  it "collects missing definitions before creating anything", :aggregate_failures do
    type = create(:type)
    source.project_types.create!(type:, variant: type.default_variant)
    project = document.fetch("project")
    project.fetch("types").first["workflow"] = "Unavailable workflow"
    project.fetch("fields") << { "name" => "Unknown project field", "fieldType" => "string" }

    result = nil
    expect { result = provision }.not_to change(Project, :count)
    expect(result).to be_failure
    expect(result.errors.full_messages).to include(
      "The target is missing the workflow 'Unavailable workflow'.",
      "The target is missing the custom field 'Unknown project field'."
    )
  end

  it "rejects a user without permission to set up the target project", :aggregate_failures do
    result = nil
    payload = document
    expect { result = provision(payload, actor: create(:user)) }.not_to change(Project, :count)
    expect(result).to be_failure
    expect(result.includes_error?(:base, :error_unauthorized)).to be(true)
  end

  it "rejects an identifier already used by a project with different configuration", :aggregate_failures do
    create(:project, identifier: target_identifier, enabled_module_names: [])

    expect(provision.includes_error?(:base, :error_conflict)).to be(true)
  end
end
