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

module ::Webhooks
  module Outgoing
    module Deliveries
      class RowComponent < OpPrimer::BorderBoxRowComponent
        alias_method :log, :model

        delegate :id, :event_name, to: :log

        def row_data
          { test_selector: "webhook-delivery-row-#{log.id}" }
        end

        def time
          log.updated_at.to_s # Force ISO8601
        end

        def response_code
          if log.response_code <= 0
            I18n.t(:label_none_parentheses)
          else
            log.response_code
          end
        end

        def response_body
          render ResponseComponent.new(log)
        end
      end
    end
  end
end
