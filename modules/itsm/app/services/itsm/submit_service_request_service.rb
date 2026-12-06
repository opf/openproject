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

module ITSM
  class SubmitServiceRequestService
    def initialize(user:, request_form:)
      @user = user
      @request_form = request_form
    end

    def call(submission, uploads:)
      return ServiceResult.failure(result: submission) unless submission.valid?

      result = nil
      WorkPackage.transaction do
        attachments = upload_files(uploads)
        result = attachments.find(&:failure?) || create_work_package(submission, attachments)
        raise ActiveRecord::Rollback if result.failure?

        result = ServiceResult.success(result: create_receipt(result.result, submission, attachments))
      end
      result
    end

    private

    def upload_files(uploads)
      return [] unless @request_form.collects?("attachments")

      uploads.map do |upload|
        Attachments::CreateService.new(user: @user)
                                  .call(file: upload, filename: upload.original_filename, container_type: "WorkPackage")
      end
    end

    def create_work_package(submission, attachments)
      WorkPackages::CreateService.new(user: @user).call(
        project: @request_form.project,
        type: @request_form.type,
        subject: submission.subject,
        description: description_for(submission),
        attachment_ids: attachments.map { |attachment| attachment.result.id },
        validate_custom_fields: true
      )
    end

    def create_receipt(work_package, submission, attachments)
      PortalRequest.create!(
        work_package:,
        type_variant: @request_form.portal_variant,
        submitted_fields: {
          description: submission.description,
          location: submission.location,
          attachments: attachments.map { |attachment| attachment.result.filename }
        }
      )
    end

    def description_for(submission)
      return submission.description unless @request_form.ask_for_location? && submission.location.present?

      location = submission.location.gsub(/\s+/, " ").gsub(/[[:punct:]]/) { |character| "\\#{character}" }
      [submission.description, "**#{I18n.t('itsm.service_portal.location')}:** #{location}"].compact_blank.join("\n\n")
    end
  end
end
