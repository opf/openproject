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

module ProjectEnablement
  # Everything a page following the "Project enablement" pattern does differently from the others:
  # which object it is about, where that object is enabled and how enabling and disabling work.
  # Subclass it once per page; the controller actions and components take care of the rest.
  class Definition
    attr_reader :subject, :user

    def initialize(subject:, user:)
      @subject = subject
      @user = user
    end

    def name = raise(SubclassResponsibilityError)

    def enabled_projects = raise(SubclassResponsibilityError)

    def enable(_projects, include_sub_items:) = raise(SubclassResponsibilityError)

    def disable(_projects) = raise(SubclassResponsibilityError)

    # The controller and path parameters of the page, e.g.
    # { controller: "/admin/cost_types/cost_type_projects", cost_type_id: subject.id }
    def route_params = raise(SubclassResponsibilityError)

    # Looked up before the shared `project_enablement` translations, key by key.
    def i18n_scope = raise(SubclassResponsibilityError)

    def toggle_all? = false

    def enabled_for_all? = false

    def toggle_all(_enable) = raise(SubclassResponsibilityError)

    # When the object applies to every project without listing them, the page shows
    # a blankslate instead of the table.
    def enabled_everywhere_implicitly? = false

    def candidate_projects = ::Project.visible(user)

    def removable_projects = enabled_projects.visible(user)

    def enabled_project_ids
      @enabled_project_ids ||= enabled_projects.pluck(:id).to_set
    end

    def path(action, **)
      Rails.application.routes.url_helpers.url_for(route_params.merge(action:, only_path: true, **))
    end

    def t(key, **)
      I18n.t("#{i18n_scope}.#{key}", default: :"project_enablement.#{key}", name:, **)
    end
  end
end
