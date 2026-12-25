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

module CustomFields
  class AttributeHelpTextsController < ApplicationController
    include ::CustomFields::AttributeHelpTextActions

    layout "admin"

    before_action :require_admin

    private

    def find_custom_field
      @custom_field = WorkPackageCustomField.configurable.find(params.expect(:custom_field_id))
    end

    def show_path
      custom_field_attribute_help_text_path(@custom_field)
    end

    def render_attribute_help_text_form(status: :ok)
      render "custom_fields/attribute_help_texts/show_work_package", status:
    end
  end
end
