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
  class ReceiveService
    class InvalidTransfer < StandardError
      attr_reader :result

      def initialize(result)
        @result = result
        super(result.errors.full_messages.to_sentence)
      end
    end

    attr_reader :source

    def initialize(application_id:, payload:)
      @application_id = application_id
      @payload = payload
    end

    def call
      ApplicationRecord.transaction(requires_new: true) do
        @source = bind_source
        source.lock!
        ensure_success(yield(self))
      end
    rescue InvalidTransfer => e
      e.result
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordNotFound
      failure(:error_conflict)
    end

    def bind_project(project)
      remote_id = @payload.dig("project", "id")
      invalid!("invalid_project") unless remote_id.is_a?(String) && remote_id.present?

      reference = ProjectReference.create_or_find_by!(project:) do |record|
        record.source = source
        record.remote_id = remote_id
      end
      conflict! unless reference.source_id == source.id && reference.remote_id == remote_id
      reference
    end

    def ensure_success(result)
      raise InvalidTransfer, result if result.failure?

      result
    end

    def invalid!(message, **interpolations)
      fail_with!(I18n.t("status_reporting_import.errors.#{message}", **interpolations))
    end

    def conflict! = fail_with!(:error_conflict)

    private

    def bind_source
      namespace = validated_namespace
      by_application = Source.find_by(oauth_application_id: @application_id)
      if by_application
        conflict! unless by_application.namespace == namespace

        return by_application
      end

      incoming = Source.create_or_find_by!(namespace:) { |record| record.oauth_application_id = @application_id }
      conflict! unless incoming.oauth_application_id == @application_id
      incoming
    end

    def validated_namespace
      source_data = @payload.is_a?(Hash) ? @payload["source"] : nil
      invalid!("invalid_source") unless source_data.is_a?(Hash) && source_data["system"] == "OpenProject"

      namespace = source_data["namespace"]
      if namespace.is_a?(String) && namespace.match?(/\Aurn:uuid:[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/i)
        return namespace.downcase
      end

      invalid!("invalid_source")
    end

    def fail_with!(message)
      raise InvalidTransfer, failure(message)
    end

    def failure(message)
      errors = ActiveModel::Errors.new(WorkPackage.new)
      errors.add(:base, message)
      ServiceResult.failure(errors:)
    end
  end
end
