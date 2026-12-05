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
  module Admin
    class RequestFormConfigurationForm < ApplicationForm
      def initialize(projects:, types:)
        super()
        @projects = projects
        @types = types
      end

      form do |f|
        f.text_field(name: :name, label: I18n.t("itsm.service_portal.form_name"), required: true, maxlength: 255)
        f.text_field(name: :summary, label: I18n.t("itsm.service_portal.summary"), maxlength: 255)
        f.text_field(name: :category, label: I18n.t("itsm.service_portal.category"), maxlength: 255)
        f.select_list(name: :project_id, label: I18n.t(:label_project), required: true) do |list|
          @projects.each do |project|
            list.option(value: project.id, label: project.name, selected: project.id == model.project_id)
          end
        end
        f.select_list(name: :type_id, label: WorkPackage.human_attribute_name(:type), required: true) do |list|
          @types.each { |type| list.option(value: type.id, label: type.name, selected: type.id == model.type_id) }
        end
        f.check_box(name: :ask_for_location, label: I18n.t("itsm.service_portal.ask_for_location"))
        f.check_box(name: :allow_attachments, label: I18n.t("itsm.service_portal.allow_attachments"))
        f.submit(name: :submit, label: I18n.t(:button_save), scheme: :primary)
      end
    end
  end
end
