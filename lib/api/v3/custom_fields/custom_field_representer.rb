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

module API
  module V3
    module CustomFields
      class CustomFieldRepresenter < ::API::Decorators::Single
        include API::Decorators::LinkedResource
        include API::Decorators::DateProperty

        def self_v3_path(*)
          api_v3_paths.custom_field(represented.id)
        end

        self_link title_getter: ->(*) { represented.name }

        property :id
        property :name
        # List custom fields were merged into hierarchy custom fields and the API represents them identically.
        # Reporting them as hierarchy keeps API clients working that already handle hierarchy fields.
        property :field_format,
                 getter: ->(*) { list? ? "hierarchy" : field_format }

        property :is_required
        property :is_multi_value, getter: ->(*) { multi_value }

        date_time_property :created_at
        date_time_property :updated_at
      end
    end
  end
end
