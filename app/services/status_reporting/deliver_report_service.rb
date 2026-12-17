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

module StatusReporting
  class DeliverReportService
    MAX_WORK_PACKAGE_ID = (2**63) - 1

    def initialize(user:, work_package:)
      @user = user
      @work_package = work_package
    end

    def available?
      eligibility_error.nil?
    end

    def call(connection_id:)
      connection = Connection.find_by(id: connection_id)
      return failure(:missing_connection) unless connection

      preparation = prepare(connection)
      return preparation if preparation.failure?

      delivery = preparation.result
      return success unless delivery

      receipt = acknowledge(connection, delivery)
      return receipt if receipt.failure?

      activity = record_activity(delivery)
      return activity if activity.failure?

      built_in_report? ? confirm_sent(delivery) : success
    end

    private

    attr_reader :user, :work_package

    def eligibility_error
      return :module_disabled unless work_package.project.module_enabled?(:status_reporting)
      return :export_forbidden unless can_export_and_edit?
      return :report_type_required unless report_type?
      return :must_be_ready if built_in_report? && !ready?

      reporter_error
    end

    def can_export_and_edit?
      user.allowed_in_work_package?(:export_work_packages, work_package) &&
        user.allowed_in_work_package?(:edit_work_packages, work_package)
    end

    def report_type?
      built_in_report? || WorkPackage::Exports::StatusReportData.enabled_for?(work_package)
    end

    def reporter_error
      reporter = ReportFields.new(work_package, current_user: user).reporter
      return :reporter_required unless reporter
      return :reporter_mismatch unless reporter == user

      nil
    end

    def built_in_report? = work_package.type.status_report?
    def ready? = work_package.status_id == Workflow.ready&.id
    def sent? = work_package.status_id == Workflow.sent&.id

    def prepare(connection)
      with_report_lock do
        error = eligibility_error
        next failure(error) if error

        prepare_delivery(connection)
      end
    end

    def with_report_lock
      result = nil
      WorkPackage.transaction(requires_new: true) do
        OpenProject::Mutex.with_advisory_lock_transaction(work_package) do
          work_package.lock!
          result = yield
        end
        raise ActiveRecord::Rollback if result.failure?
      end
      result
    end

    def can_confirm_sent?
      status = Workflow.sent
      return false unless status

      contract = WorkPackages::UpdateContract.new(work_package, user, options: { confirm_status_report_delivery: true })
      contract.assignable_statuses.exists?(status.id)
    end

    def prepare_delivery(connection)
      deliveries = delivery_scope(connection)
      pending = deliveries.awaiting_completion.order(:revision).first
      return resume(pending) if pending

      prepare_current_delivery(connection, deliveries)
    end

    def prepare_current_delivery(connection, deliveries)
      return failure(:transition_forbidden) if built_in_report? && !can_confirm_sent?

      payload = export_payload
      report = payload.fetch(:report)
      error = validation_error(report)
      return failure(error) if error
      return prepare_legacy(connection, report, payload) unless built_in_report?

      prepared = latest_snapshot(deliveries, payload) || store_delivery(connection, payload, next_revision)
      resume(prepared)
    end

    def delivery_scope(connection)
      Delivery.where(work_package:, connection:, destination_url: connection.url).with_snapshot
    end

    def latest_snapshot(deliveries, payload)
      latest = deliveries.order(:revision).last
      latest if latest&.content_digest == content_digest(payload)
    end

    def next_revision
      Delivery.where(work_package:).maximum(:revision).to_i + 1
    end

    def prepare_legacy(connection, report, payload)
      identity = period_attributes(report).merge(connection:, work_package:, revision: report.fetch(:revision))
      existing = Delivery.find_by(identity)
      return success if existing && existing.snapshot.nil?
      return failure(:legacy_revision_used) if existing && existing.content_digest != content_digest(payload)

      resume(existing || store_delivery(connection, payload, report.fetch(:revision)))
    end

    def resume(delivery)
      return failure(:previous_sender_required) unless delivery.actor_id == user.id

      ServiceResult.success(result: delivery)
    end

    def validation_error(report)
      return :revision_required unless built_in_report? || report[:revision]
      return :period_required unless report.fetch(:period).values.all?(&:present?)

      nil
    end

    def export_payload
      WorkPackage::Exports::StatusReportJson.new(work_package, current_user: user, delivery: true).export
    end

    def content_digest(payload)
      payload = payload.merge(report: payload.fetch(:report).except(:revision)) if built_in_report?
      Digest::SHA256.hexdigest(canonical_payload(payload).to_json)
    end

    def canonical_payload(value)
      case value
      when Hash then value.sort_by { |key, _| key.to_s }.to_h.transform_values { |member| canonical_payload(member) }
      when Array then value.map { |member| canonical_payload(member) }
      else value
      end
    end

    def store_delivery(connection, payload, revision)
      delivery_id = SecureRandom.uuid
      report = payload.fetch(:report)
      snapshot = payload.merge(deliveryId: delivery_id, report: report.merge(revision:))
      Delivery.create!(period_attributes(report).merge(
                         connection:, work_package:, revision:, delivery_id:, actor: user,
                         snapshot: snapshot.to_json, content_digest: content_digest(payload),
                         destination_name: connection.name, destination_url: connection.url
                       ))
    end

    def period_attributes(report)
      period = report.fetch(:period)
      { period_start: period.fetch(:start), period_end: period.fetch(:end) }
    end

    def acknowledge(connection, delivery)
      return success unless start_request(delivery)

      result = RemoteClient.new(connection:, user:).post_report(delivery.snapshot)
      return reject(delivery, result) if result.failure?

      target_id = target_work_package_id(result.result["workPackageId"])
      return failure(:receipt_missing) unless target_id

      mark_acknowledged(delivery, target_id)
      success
    end

    def target_work_package_id(value)
      value = value.to_i if value.is_a?(String) && value.match?(/\A[1-9][0-9]{0,18}\z/)
      value if value.is_a?(Integer) && value.between?(1, MAX_WORK_PACKAGE_ID)
    end

    def mark_acknowledged(delivery, target_id)
      delivery.with_lock do
        next if delivery.target_work_package_id.present?

        delivery.update!(acknowledged_at: delivery.acknowledged_at || Time.current,
                         rejected_at: nil,
                         target_work_package_id: target_id)
      end
    end

    def start_request(delivery)
      delivery.with_lock do
        next false if delivery.acknowledged? && (delivery.target_work_package_id || delivery.activity_recorded_at)

        delivery.update!(rejected_at: nil) if delivery.rejected_at?
        true
      end
    end

    def reject(delivery, result)
      if %i[rejected missing_permission authorization_needed].include?(result.result)
        delivery.with_lock do
          delivery.update!(rejected_at: Time.current) unless delivery.acknowledged?
        end
      end

      failure(:remote_error, message: result.message)
    end

    def record_activity(delivery)
      with_report_lock do
        delivery.reload
        next success if delivery.activity_recorded_at?

        report = AddWorkPackageNoteService.new(user:, work_package:).call(activity_note(delivery), send_notifications: false)
        delivery.update!(activity_recorded_at: Time.current) if report.success?
        report
      end
    end

    def activity_note(delivery)
      path = Rails.application.routes.url_helpers.status_reporting_delivery_path(delivery.delivery_id)
      destination = delivery.destination_name.squish.gsub(/[[:punct:]]/) { |character| "\\#{character}" }
      I18n.t("status_reporting.delivery.activity_with_snapshot", destination:, target: delivery.target_work_package_url, path:)
    end

    def confirm_sent(delivery)
      with_report_lock do
        next success if sent?
        next failure(:changed_during_delivery) unless current_snapshot?(delivery)
        next failure(:transition_forbidden) unless can_confirm_sent?

        WorkPackages::UpdateService
          .new(user:, model: work_package, contract_options: { confirm_status_report_delivery: true })
          .call(status_id: Workflow.sent.id, send_notifications: false)
      end
    end

    def current_snapshot?(delivery)
      eligibility_error.nil? && content_digest(export_payload) == delivery.content_digest
    end

    def success = ServiceResult.success(result: work_package)

    def failure(key, **)
      errors = ActiveModel::Errors.new(work_package)
      errors.add(:base, I18n.t("status_reporting.delivery.errors.#{key}", **))
      ServiceResult.failure(result: work_package, errors:)
    end
  end
end
