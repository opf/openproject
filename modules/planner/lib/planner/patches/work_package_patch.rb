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

module Planner::Patches::WorkPackagePatch
  extend ActiveSupport::Concern

  included do
    singleton_class.prepend HiddenFromAdministrators

    after_save :link_referenced_work_packages, if: :saved_change_to_subject?
  end

  module HiddenFromAdministrators
    def allowed_to(user, permission)
      return super unless Planner::AdminAccess.restricted?(user)

      super.where.not(project_id: Project.personal_workspaces_closed_to(user))
    end
  end

  private

  def link_referenced_work_packages
    return unless project&.personal_workspace? && User.current.logged?

    (Planner::References.for(User.current, [self]).values.uniq - [self]).each do |work_package|
      Planner::TaskLink.find_or_create_by!(user: User.current, task: self, work_package:)
    end
  end
end
