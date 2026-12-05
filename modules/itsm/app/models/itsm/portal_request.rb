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
  class PortalRequest < ApplicationRecord
    self.table_name = "itsm_portal_requests"

    RECEIPT_PURPOSE = :itsm_service_request_receipt

    belongs_to :work_package
    belongs_to :type_variant, optional: true

    def configuration = PortalConfiguration.for(type_variant)

    def receipt_token = signed_id(purpose: RECEIPT_PURPOSE)

    def receipt_value(field)
      case field
      when "subject" then work_package.subject
      when "status" then work_package.status.name
      when "priority" then work_package.priority.name
      when "attachments" then Array(submitted_fields[field]).join(", ")
      else submitted_fields[field]
      end
    end
  end
end
