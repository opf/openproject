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
module Webhooks
  module Outgoing
    class SelectedProjectsForm < ApplicationForm
      form do |f|
        f.project_autocompleter(
          name: :selected_project_ids,
          label: I18n.t("webhooks.outgoing.form.selected_project_ids.title"),
          visually_hide_label: true,
          invalid: model.errors.include?(:project_ids),
          validation_message: model.errors.messages_for(:project_ids).to_sentence.presence,
          autocomplete_options: {
            multiple: true,
            focusDirectly: false,
            with_search_icon: true,
            model: selected_projects.map { |project| { id: project.id, name: project.name } },
            inputValue: selected_projects.map(&:id),
            inputName: "webhook[selected_project_ids]",
            data: { test_selector: "webhook-selected-projects" }
          }
        )
      end

      private

      def selected_projects
        @selected_projects ||= model.all_projects? ? [] : model.projects.to_a
      end
    end
  end
end
