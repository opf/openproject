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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Planner
  # Leads to a module of "My space" without knowing its project, which is created on first use.
  class SpacesController < ApplicationController
    include Planner::RequestContext

    MODULES = %w[work_packages boards meetings documents wiki].freeze

    authorization_checked! :show

    def show
      redirect_to module_path(params[:module])
    end

    private

    def module_path(name)
      case name
      when "work_packages" then project_work_packages_path(planner_project)
      when "boards" then project_work_package_boards_path(planner_project)
      when "meetings" then project_meetings_path(planner_project)
      when "documents" then project_documents_path(planner_project)
      when "wiki" then project_wiki_path(planner_project, planner_project.wiki.start_page)
      end
    end
  end
end
