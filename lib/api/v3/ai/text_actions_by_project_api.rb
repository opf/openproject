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

module API
  module V3
    module AI
      class TextActionsByProjectAPI < ::API::OpenProjectAPI
        resource :ai_text_actions do
          params do
            requires :typeId, type: Integer, desc: "Type of the work package that is about to be created"
          end
          after_validation do
            authorize_in_project(:add_work_packages, project: @project)
            @type = @project.enabled_types.find(params[:typeId])
          end

          get do
            context = ::AI::TextTransforms::Context.for_new_work_package(project: @project, type: @type)
            availability = ::AI::TextTransforms::Availability.new(user: current_user)
            actions = availability.actions_for(context)
            instructions_allowed = availability.instructions.available?
            self_link = api_v3_paths.ai_text_actions_by_project(@project.id, type_id: @type.id)

            TextActionCollectionRepresenter.new(actions, self_link:, current_user:, instructions_allowed:)
          end
        end
      end
    end
  end
end
