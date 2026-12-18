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

require "digest"

module StatusReporting
  class ImportReportService
    Result = Data.define(:work_package, :replayed, :created)
    DELIVERY_ID_FORMAT = /\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/i

    def initialize(user:, payload:, transfer:)
      @user = user
      @payload = payload
      @transfer = transfer
      @attributes = ImportAttributes.new(transfer:)
    end

    def call
      validate_payload
      project = target_project(@payload["project"]["identifier"])
      @project_reference = @transfer.bind_project(project)
      reference = report_reference
      if (revision = received_revision(reference))
        return replay(reference, revision)
      end

      @transfer.conflict! if reference.revision && @revision <= reference.revision

      import_revision(reference, project)
    end

    private

    def received_revision(reference)
      if @delivery_id && (revision = Revision.find_by(delivery_id: @delivery_id))
        @transfer.conflict! unless revision.work_package_reference == reference
        return revision
      end

      reference.revisions.find_by(number: @revision)
    end

    def import_revision(reference, project)
      type = report_type(project)
      update_project(project, type)
      created = reference.new_record?
      report = save_report(reference, project, type)
      items.each { |item| save_related_item(report, item) }
      record_revision(report, reference)
      RunReceiveAutomationsService.new(user: @user).call(work_package: report, created:)
      ServiceResult.success(result: Result.new(work_package: report, replayed: false, created:))
    end

    def report_type(project)
      type = @attributes.work_package_type(@report, project)
      candidate = WorkPackage.new(project:, type:)
      unless WorkPackage::Exports::StatusReportData.enabled_for?(candidate)
        @transfer.invalid!("missing_status_report_variant", name: type.name)
      end

      type
    end

    def validate_payload
      @report = @payload["report"]
      unless @payload.values_at("format", "formatVersion") == %w[openreport 0.1] &&
        @payload["project"].is_a?(Hash) && document_reference?(@report)
        @transfer.invalid!("invalid_payload")
      end

      validate_revision
      validate_delivery_id
      validate_period
    end

    def validate_revision
      @revision = @report["revision"]
      unless @revision.is_a?(Integer) && @revision.between?(1, 2_147_483_647) && document_reference?(@report["reporter"])
        @transfer.invalid!("invalid_revision")
      end
    end

    def validate_delivery_id
      return unless @payload.key?("deliveryId")

      @delivery_id = @payload["deliveryId"]
      unless @delivery_id.is_a?(String) && DELIVERY_ID_FORMAT.match?(@delivery_id)
        @transfer.invalid!("invalid_payload")
      end
    end

    def document_reference?(value)
      value.is_a?(Hash) && value["id"].is_a?(String) && value["id"].present?
    end

    def validate_period
      period = @report["period"]
      @transfer.invalid!("invalid_period") unless period.is_a?(Hash)
      @period_start = date(period["start"])
      @period_end = date(period["end"])
      @transfer.invalid!("invalid_period") if @period_end < @period_start
    end

    def target_project(identifier)
      project = Project.visible(@user).find_by(identifier:) if identifier.is_a?(String)
      @transfer.invalid!("missing_project", identifier: identifier.to_s) unless project&.project?
      project
    end

    def report_reference
      owner = @transfer.source
      period = { period_start: @period_start, period_end: @period_end }
      reference = @project_reference.work_package_references.find_by(period)
      remote = owner.work_package_references.find_by(remote_id: @report["id"])

      @transfer.conflict! if remote && remote != reference

      reference || owner.work_package_references.new(
        remote_id: @report["id"], project_reference_id: @project_reference.id, **period
      )
    end

    def replay(reference, revision)
      @transfer.conflict! unless revision.payload_digest == payload_digest
      work_package = visible_work_package(reference)
      ServiceResult.success(result: Result.new(work_package:, replayed: true, created: false))
    end

    def payload_digest
      @payload_digest ||= Digest::SHA256.hexdigest(canonical(@payload).to_json)
    end

    def canonical(value)
      case value
      when Hash then value.sort.to_h.transform_values { |member| canonical(member) }
      when Array then value.map { |member| canonical(member) }
      else value
      end
    end

    def update_project(project, type)
      data = @payload["project"]
      source_updated_at = timestamp(data["updatedAt"])
      previous = @project_reference.source_updated_at
      return if previous && source_updated_at < previous

      attributes = @attributes.project_attributes(data, project, type)
      service = Projects::UpdateService.new(user: @user, model: project)
      @transfer.ensure_success(service.call(**attributes))
      @project_reference.update!(source_updated_at:)
    end

    def save_report(reference, project, type)
      attributes = @attributes.work_package_attributes(@report, project, type, import_status: !type.status_report?)
      attributes[:start_date] = @period_start
      attributes[:due_date] = @period_end
      set_report_fields(attributes, project, type)
      if reference.persisted?
        @transfer.conflict! unless reference.remote_id == @report["id"]
        update_work_package(visible_work_package(reference), attributes)
      else
        create_work_package(project, attributes)
      end
    end

    def set_report_fields(attributes, project, type)
      if type.status_report?
        attributes[:reporter_id] = @user.id
      else
        set_legacy_report_fields(attributes, WorkPackage.new(project:, type:))
      end
    end

    def set_legacy_report_fields(attributes, work_package)
      settings = work_package.type_variant.pdf_export_templates.settings_for("status_report")
      configured = {
        revision_custom_field_id: ["int", @revision],
        reporter_custom_field_id: ["user", @user.id]
      }
      configured.each do |setting, (format, value)|
        next if settings[setting].blank?

        field = report_field(work_package, settings[setting], format)
        attributes[field.attribute_name.to_sym] = value
      end
    end

    def report_field(work_package, field_id, format)
      field = work_package.available_custom_fields.find { |custom_field| custom_field.id.to_s == field_id.to_s }
      @transfer.invalid!("invalid_report_field") unless field&.field_format == format && !field.multi_value?

      field
    end

    def items
      entries = array(@payload.fetch("sections", [])).flat_map { |section| section_items(section) }
      entries.each { |item| validate_related_item(item) }
      entries.group_by { |item| item["id"] }.values.map { |group| merge_items(group) }
    end

    def section_items(section)
      @transfer.invalid!("invalid_payload") unless section.is_a?(Hash)
      array(section["items"])
    end

    def validate_related_item(item)
      @transfer.invalid!("invalid_payload") unless document_reference?(item) && item["id"] != @report["id"]
    end

    def merge_items(group)
      common = group.map { |item| item.except("attributes", "relations") }.uniq
      @transfer.conflict! unless common.one?

      selected_fields = group.flat_map { |item| array(item.fetch("attributes", [])) }.uniq
      relations = group.flat_map { |item| array(item.fetch("relations", [])) }.uniq
      common.first.merge("attributes" => selected_fields, "relations" => relations)
    end

    def save_related_item(report, item)
      reference = @transfer.source.work_package_references.find_or_initialize_by(remote_id: item["id"])
      @transfer.conflict! if reference.project_reference_id

      source_updated_at = timestamp(item["updatedAt"])
      work_package =
        if reference.source_updated_at && source_updated_at < reference.source_updated_at
          visible_work_package(reference)
        else
          save_related_work_package(reference, report.project, item, source_updated_at)
        end
      relate(report, work_package, item["relations"])
    end

    def save_related_work_package(reference, report_project, item, source_updated_at)
      project_reference = item["project"]
      @transfer.invalid!("invalid_payload") if project_reference && !project_reference.is_a?(Hash)
      project = project_reference ? target_project(project_reference["identifier"]) : report_project
      type = @attributes.work_package_type(item, project)
      attributes = @attributes.work_package_attributes(item, project, type)
      work_package = if reference.persisted?
                       update_work_package(visible_work_package(reference), attributes.merge(project:))
                     else
                       create_work_package(project, attributes)
                     end
      reference.update!(work_package:, source_updated_at:)
      work_package
    end

    def create_work_package(project, attributes)
      service = WorkPackages::CreateService.new(user: @user)
      @transfer.ensure_success(service.call(**attributes, project:, send_notifications: false)).result
    end

    def update_work_package(work_package, attributes)
      service = WorkPackages::UpdateService.new(user: @user, model: work_package)
      @transfer.ensure_success(service.call(**attributes, send_notifications: false)).result
    end

    def visible_work_package(reference)
      work_package = WorkPackage.visible(@user).find_by(id: reference.work_package_id)
      @transfer.invalid!("inaccessible_work_package") unless work_package
      work_package
    end

    def relate(report, item, relations)
      relations = [{ "type" => Relation::TYPE_RELATES, "direction" => "outgoing" }] if relations.empty?
      relations.each do |relation|
        type, direction, lag = relation_attributes(relation)
        from, to = direction == "outgoing" ? [report, item] : [item, report]
        create_relation(from, to, type, lag)
      end
    end

    def relation_attributes(relation)
      if relation.is_a?(Hash) && Relation::TYPES.key?(relation["type"]) &&
        %w(incoming outgoing).include?(relation["direction"])
        return relation.values_at("type", "direction", "lag")
      end

      @transfer.invalid!("invalid_relation")
    end

    def create_relation(from, to, type, lag)
      existing = Relation.find_by(from:, to:) || Relation.find_by(from: to, to: from)
      return update_relation(existing, from, type, lag) if existing

      service = Relations::CreateService.new(user: @user)
      @transfer.ensure_success(service.call(from:, to:, relation_type: type, lag:, send_notifications: false))
    end

    def update_relation(existing, from, type, lag)
      @transfer.conflict! unless existing.relation_type_for(from) == type
      return unless existing.follows? && !lag.nil? && existing.lag != lag

      service = Relations::UpdateService.new(user: @user, model: existing)
      @transfer.ensure_success(service.call(lag:))
    end

    def record_revision(report, reference)
      note = if @delivery_id
               I18n.t("status_reporting_import.received_report", delivery_id: @delivery_id)
             else
               I18n.t("status_reporting_import.imported_revision", revision: @revision)
             end
      journal = Journals::CreateService.new(report, @user).call(notes: note, skip_aggregation: true)
      @transfer.ensure_success(journal)
      reference.update!(work_package: report, revision: @revision)
      reference.revisions.create!(number: @revision, delivery_id: @delivery_id, payload_digest:)
    end

    def timestamp(value)
      Time.iso8601(value).round(6)
    rescue ArgumentError, TypeError
      @transfer.invalid!("invalid_timestamp")
    end

    def date(value)
      parsed = Date.iso8601(value)
      @transfer.invalid!("invalid_period") unless parsed.iso8601 == value
      parsed
    rescue ArgumentError, TypeError
      @transfer.invalid!("invalid_period")
    end

    def array(value)
      @transfer.invalid!("invalid_payload") unless value.is_a?(Array)
      value
    end
  end
end
