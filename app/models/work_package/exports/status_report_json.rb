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

class WorkPackage::Exports::StatusReportJson
  def initialize(work_package, current_user:, delivery: false)
    @work_package = work_package
    @current_user = current_user
    @delivery = delivery
    @data = WorkPackage::Exports::StatusReportData.new(work_package, current_user:)
  end

  def filename = "status-report-#{work_package.id}.json"

  def export
    {
      format: "openreport",
      formatVersion: "0.1",
      source: { system: "OpenProject", namespace: "urn:uuid:#{Setting.installation_uuid}" },
      project: project_data,
      report: report_data,
      sections: sections
    }
  end

  private

  attr_reader :work_package, :current_user, :data

  delegate :project, to: :work_package

  def project_data
    project_status.merge(
      id: project.id.to_s,
      identifier: project.identifier,
      name: project.name,
      description: project.description,
      updatedAt: project.updated_at.iso8601(6),
      attributes: project_attributes
    )
  end

  def project_status
    {
      status: project.status_code,
      statusDescription: project.status_explanation,
      progressPercent: project.progress_percent
    }
  end

  def project_attributes
    return [] unless current_user.allowed_in_project?(:view_project_attributes, project)

    fields = project.available_custom_fields_for_variant(work_package.type_variant.id)
    custom_attributes(project, fields)
  end

  def report_data
    work_package_reference(work_package).merge(
      period:,
      summary: work_package.description,
      attributes: custom_attributes(work_package, report_fields),
      **report_signoff
    )
  end

  def report_signoff
    reporter = report_fields_configuration.reporter
    { revision: report_fields_configuration.revision, reporter: reporter && person_reference(reporter) }.compact
  end

  def report_fields_configuration
    @report_fields_configuration ||= StatusReporting::ReportFields.new(work_package, current_user:)
  end

  def period
    { start: work_package.start_date&.iso8601, end: work_package.due_date&.iso8601 }
  end

  def report_fields
    field_ids = configured_report_field_ids
    if work_package.status_report?
      field_ids -= [report_fields_configuration.reporter_field_id, report_fields_configuration.revision_field_id]
    elsif @delivery
      field_ids.delete(report_fields_configuration.reporter_field_id)
    end
    work_package.available_custom_fields.select { |field| field_ids.include?(field.id) }
  end

  def configured_report_field_ids
    keys = work_package.type_variant.attribute_groups.grep(Type::AttributeGroup)
                       .flat_map { |group| group.active_members(project) }
    keys.filter_map do |key|
      CustomField.id_from_attribute_name(key) if CustomField.custom_field_attribute?(key)
    end
  end

  def sections
    data.query_groups.map do |group|
      {
        id: group.key.to_s,
        name: group.title,
        items: data.related_work_packages(group).map { |item| related_item(item, group.query) }
      }
    end
  end

  def related_item(item, query)
    work_package_reference(item).merge(
      project: { identifier: item.project.identifier },
      updatedAt: item.updated_at.iso8601(6),
      startDate: item.start_date&.iso8601,
      dueDate: item.due_date&.iso8601,
      attributes: custom_attributes(item, related_fields(item, query)),
      relations: data.relations_for(item)
    )
  end

  def work_package_reference(item)
    {
      id: item.id.to_s,
      identifier: item.display_id.to_s,
      title: item.subject,
      type: reference(item.type, system_key: item.type.system_key),
      workflowStatus: reference(item.status, system_key: StatusReporting::Workflow.key_for(item.status))
    }
  end

  def related_fields(item, query)
    columns = query.columns.map { |column| column.name.to_s }
    item.available_custom_fields.select { |field| columns.include?(field.column_name) }
  end

  def custom_attributes(object, fields)
    project = object.is_a?(Project) ? object : object.project
    fields.filter_map do |field|
      custom_attribute(object, field) if field.visible?(current_user, project:)
    end
  end

  def custom_attribute(object, field)
    value = encode_value(object.typed_custom_value_for(field))
    return if !@delivery && (value.nil? || value == [])

    { id: field.id.to_s, name: field.name, fieldType: field.field_format, value: }.tap do |attribute|
      attribute[:semanticKey] = field.semantic_key if field.semantic_key.present?
    end
  end

  def encode_value(value)
    case value
    when Array then value.filter_map { |entry| encode_value(entry) }
    when Group then reference(value).merge(kind: "group")
    when User then person_reference(value)
    when Version then reference(value).merge(kind: "version")
    when CustomField::Hierarchy::Item then { id: value.id.to_s, name: value.label, kind: "hierarchyItem" }
    when Date, Time, ActiveSupport::TimeWithZone then value.iso8601
    when String, Numeric, true, false then value
    end
  end

  def person_reference(person)
    reference(person).merge(kind: "person").tap do |reference|
      reference[:login] = person.login if @delivery
    end
  end

  def reference(record, system_key: nil)
    { id: record.id.to_s, name: record.name, systemKey: system_key }.compact
  end
end
