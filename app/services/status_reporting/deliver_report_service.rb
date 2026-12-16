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
    def initialize(user:, work_package:)
      @user = user
      @work_package = work_package
    end

    def call(connection_id:)
      connection = Connection.find_by(id: connection_id)
      error = preflight_error(connection)
      return failure(error) if error

      payload = WorkPackage::Exports::StatusReportJson.new(work_package, current_user: user, delivery: true).export
      error = validation_error(payload.fetch(:report))
      return failure(error) if error

      deliver(connection, payload)
    end

    private

    attr_reader :user, :work_package

    def preflight_error(connection)
      return :export_forbidden unless user.allowed_in_work_package?(:export_work_packages, work_package)
      return :export_forbidden unless user.allowed_in_work_package?(:edit_work_packages, work_package)
      return :report_type_required unless WorkPackage::Exports::StatusReportData.enabled_for?(work_package)
      return :missing_connection unless connection

      nil
    end

    def deliver(connection, payload)
      result = RemoteClient.new(connection:, user:).post_report(payload)
      return failure(:remote_error, message: result.message) if result.failure?
      return failure(:receipt_missing) if result.result["workPackageId"].blank?

      record_delivery(connection, payload.fetch(:report))
    end

    def validation_error(report)
      return :revision_required unless report[:revision]
      return :reporter_required unless report[:reporter]
      return :reporter_mismatch unless report[:reporter][:id] == user.id.to_s
      return :period_required unless report[:period].values.all?(&:present?)

      nil
    end

    def record_delivery(connection, report)
      identity = {
        connection:,
        work_package:,
        period_start: report[:period][:start],
        period_end: report[:period][:end],
        revision: report[:revision]
      }

      work_package.with_lock do
        return ServiceResult.success(result: work_package) if Delivery.exists?(identity)

        write_activity(connection, report[:revision]).tap do |result|
          Delivery.create!(identity) if result.success?
        end
      end
    end

    def write_activity(connection, revision)
      notes = I18n.t("status_reporting.delivery.activity", destination: connection.name, revision:)
      AddWorkPackageNoteService.new(user:, work_package:).call(notes, send_notifications: false)
    end

    def failure(key, **)
      errors = ActiveModel::Errors.new(work_package)
      errors.add(:base, I18n.t("status_reporting.delivery.errors.#{key}", **))
      ServiceResult.failure(result: work_package, errors:)
    end
  end
end
