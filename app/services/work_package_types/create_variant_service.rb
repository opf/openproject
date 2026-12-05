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

module WorkPackageTypes
  class CreateVariantService < ::BaseServices::Create
    def initialize(user:, type:, contract_class: nil, contract_options: {})
      @type = type
      super(user:, contract_class:, contract_options:)
    end

    protected

    attr_reader :type

    def instance_class = TypeVariant

    def instance(_params)
      base = type.default_variant

      type.variants.new(workflow: base.workflow,
                        form_configuration: base.form_configuration,
                        required_attributes: base.required_attributes,
                        linked_aspects: TypeVariant::ASPECTS.dup)
    end

    def default_contract_class = CreateVariantContract

    def persist(service_result)
      variant = service_result.result
      if variant.project && variant.has_attribute?(:itsm_portal_configuration)
        source = ProjectType.find_by(project: variant.project, type:)&.variant
        variant.itsm_portal_configuration = source.itsm_portal_configuration if source && !source.default?
      end

      super
    end
  end
end
