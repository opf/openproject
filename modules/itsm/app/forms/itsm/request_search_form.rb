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
  class RequestSearchForm < ApplicationForm
    def initialize(projects:, types:)
      super()
      @projects = projects
      @types = types
    end

    form do |f|
      f.group(layout: :horizontal) do |group|
        group.text_field(name: :q, type: :search, label: I18n.t("itsm.service_portal.search"), input_width: :medium)
        group.select_list(name: :type_id, label: WorkPackage.human_attribute_name(:type), input_width: :small) do |list|
          list.option(value: "", label: I18n.t(:label_all_uppercase))
          @types.each { |type| list.option(value: type.id, label: type.name, selected: type.id.to_s == model.type_id) }
        end
        group.select_list(name: :project_id, label: I18n.t(:label_project), input_width: :small) do |list|
          list.option(value: "", label: I18n.t(:label_all_uppercase))
          @projects.each do |project|
            list.option(value: project.id, label: project.name, selected: project.id.to_s == model.project_id)
          end
        end
        group.select_list(name: :sort, label: I18n.t(:label_sort), input_width: :small) do |list|
          list.option(value: "", label: I18n.t("itsm.service_portal.alphabetical"))
          list.option(value: "newest", label: I18n.t("itsm.service_portal.newest"), selected: model.sort == "newest")
        end
        group.submit(name: :submit, label: I18n.t(:label_search))
      end
    end
  end
end
