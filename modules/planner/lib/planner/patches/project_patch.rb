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

module Planner::Patches::ProjectPatch
  extend ActiveSupport::Concern

  included do
    store_attribute :settings, :personal_workspace, :boolean

    # Without a bind parameter, as the activity queries embed this in raw SQL.
    scope :personal_workspaces, -> { where(%q(projects.settings @> '{"personal_workspace": true}')) }

    prepend FixedCapabilities
    singleton_class.prepend HiddenFromAdministrators
  end

  class_methods do
    def personal_workspace_of(user)
      active.personal_workspaces.find_by(id: user.pref.planner_project_id)
    end

    def personal_workspaces_closed_to(user)
      own = Member.where(member_conditions(user)).where.not(project_id: nil)

      unscoped.personal_workspaces.where.not(id: own.select(:project_id))
    end
  end

  # Administrators are otherwise granted access to all projects without checking memberships.
  module HiddenFromAdministrators
    def allowed_to(user, permission)
      scope = Planner::AdminAccess.restricted?(user) ? super.where.not(id: personal_workspaces_closed_to(user)) : super
      return scope if allowed_to_permissions(permission).any? { FixedCapabilities.include_permission?(it.name) }

      scope.where.not(id: unscoped.personal_workspaces)
    end

    # Sharing a to-do does not reveal the workspace it is in.
    def visible(user = User.current)
      super.where.not(id: personal_workspaces_closed_to(user))
    end

    def visible_including_archived(user = User.current)
      Planner::AdminAccess.restricted?(user) ? super.where.not(id: personal_workspaces_closed_to(user)) : super
    end
  end

  # The permissions a project allows are checked before administrators are granted everything. Leaving out
  # all others here keeps anyone from configuring or archiving a personal workspace, or adding members to it.
  module FixedCapabilities
    def self.include_permission?(name)
      Planner::SetupService::ROLE_PERMISSIONS.include?(name) || OpenProject::AccessControl.permission(name).public?
    end

    def allowed_permissions
      personal_workspace? ? super.select { FixedCapabilities.include_permission?(it) } : super
    end

    def open_to_administrator?(user)
      !personal_workspace? || !Planner::AdminAccess.restricted?(user) ||
        Member.exists?(project_id: id, user_id: user.id, entity_type: nil)
    end
  end
end
