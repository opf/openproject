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
  class RequestDetailsForm < ApplicationForm
    def initialize(request_form:)
      super()
      @request_form = request_form
    end

    form do |f|
      f.text_field(name: :subject,
                   label: WorkPackage.human_attribute_name(:subject),
                   required: true,
                   maxlength: 255,
                   autofocus: true)
      f.text_field(name: :project_name, label: I18n.t(:label_project), value: @request_form.project.name, disabled: true)
      if @request_form.collects?("description")
        f.text_area(name: :description, label: WorkPackage.human_attribute_name(:description), rows: 5)
      end
      if @request_form.collects?("location")
        f.text_field(name: :location, label: I18n.t("itsm.service_portal.location"), maxlength: 255)
      end
    end
  end
end
