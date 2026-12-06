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
      class TextActionsByWorkPackageAPI < ::API::OpenProjectAPI
        resource :ai_text_actions do
          helpers do
            def comments?
              params[:area] == ::AI::TextTransforms::Context::COMMENTS
            end
          end

          params do
            optional :area, type: String, values: [::AI::TextTransforms::Context::COMMENTS],
                            desc: "The editor the actions are listed for, the description if left out"
          end

          after_validation do
            permissions = comments? ? ::AI::TextTransforms::ResolveContext::COMMENT_PERMISSIONS : :edit_work_packages
            authorize_in_work_package(permissions, work_package: @work_package)
          end

          get do
            area = comments? ? :work_package_comments : :work_package_description
            context = ::AI::TextTransforms::Context.for_work_package(@work_package, area:)
            availability = ::AI::TextTransforms::Availability.new(user: current_user)
            actions = availability.actions_for(context)
            instructions_allowed = availability.instructions.available?
            self_link = api_v3_paths.ai_text_actions_by_work_package(@work_package.id, area: params[:area])

            TextActionCollectionRepresenter.new(actions, self_link:, current_user:, instructions_allowed:)
          end
        end
      end
    end
  end
end
