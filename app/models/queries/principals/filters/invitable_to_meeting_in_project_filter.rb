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

class Queries::Principals::Filters::InvitableToMeetingInProjectFilter <
  Queries::Principals::Filters::PrincipalFilter
  include Queries::Filters::Shared::ProjectIds

  def allowed_values
    Project.visible(User.current).active.pluck(:name, :id)
  end

  def type
    :list_optional
  end

  def self.key
    :invitable_to_meeting_in_project
  end

  def human_name
    "invitable_to_meeting"
  end

  def apply_to(query_scope)
    case operator
    when "="
      query_scope.visible.where(id: members_with_view_meetings.select(:user_id))
    when "!"
      query_scope.visible.where.not(id: members_with_view_meetings.select(:user_id))
    end
  end

  private

  def type_strategy
    @type_strategy ||= ::Queries::Filters::Strategies::StrictProjectListOptional.new(self)
  end

  def members_with_view_meetings
    Member.of_project(project_ids)
          .joins(member_roles: { role: :role_permissions })
          .where(role_permissions: { permission: "view_meetings" })
  end
end
