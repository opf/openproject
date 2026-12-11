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

module Workflows
  class CreateService < ::BaseServices::Create
    protected

    def instance_class = Workflow

    def default_contract_class = CreateContract

    def set_attributes_params(params)
      attributes = super.except(:copy_from_id)
      attributes[:default_status_id] ||= copy_source&.default_status_id
      attributes
    end

    def after_perform(service_call)
      Workflows::StatusTransition.copy(copy_source, nil, service_call.result, nil) if copy_source

      service_call
    end

    private

    def copy_source
      return @copy_source if defined?(@copy_source)

      @copy_source = Workflow.find_by(id: params[:copy_from_id])
    end
  end
end
