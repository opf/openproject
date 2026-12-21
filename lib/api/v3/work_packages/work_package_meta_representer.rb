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
    module WorkPackages
      class WorkPackageMetaRepresenter < ::API::Decorators::Single
        property :validate_custom_fields,
                 exec_context: :decorator,
                 getter: ->(*) do
                   # Default to nil (use existing behavior)
                   represented.validate_custom_fields
                 end,
                 setter: ->(fragment:, **) do
                   represented.validate_custom_fields = fragment
                 end

        property :skip_default_assignee,
                 exec_context: :decorator,
                 getter: ->(*) { represented.skip_default_assignee },
                 setter: ->(fragment:, **) { represented.skip_default_assignee = fragment }

        def model_required?
          false
        end
      end
    end
  end
end
