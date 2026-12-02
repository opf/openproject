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
    module Schemas
      class SchemaCollectionRepresenter <
        ::API::Decorators::UnpaginatedCollection
        def initialize(represented, self_link:, current_user:, form_embedded: false, excludes: {})
          self.form_embedded = form_embedded
          @excludes = excludes || {}

          super(represented, self_link:, current_user:)
        end

        collection :elements,
                   getter: ->(*) {
                     represented.map do |model|
                       self_link = model_self_link(model)

                       element_decorator.create(model,
                                                self_link:,
                                                current_user:,
                                                form_embedded:,
                                                excludes: @excludes)
                     end
                   },
                   exec_context: :decorator,
                   embedded: true

        private

        attr_accessor :form_embedded

        def model_self_link(_model)
          raise SubclassResponsibilityError
        end
      end
    end
  end
end
