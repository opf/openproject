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

module Backlogs::Sprints
  class ResolveLeftoverContract < ModelContract
    validate :user_allowed_to_resolve
    validate :sprint_is_leftover
    validate :destination_is_assignable

    def self.model
      Sprint
    end

    private

    def project = options[:project]

    def destination = options[:destination]

    def user_allowed_to_resolve
      errors.add(:base, :error_unauthorized) unless user.allowed_in_project?(:manage_sprint_items, project)
    end

    def sprint_is_leftover
      errors.add(:base, :not_leftover) unless model.leftover_in?(project)
    end

    def destination_is_assignable
      return if destination && (destination.sprint.nil? || assignable_sprint?(destination.sprint))

      errors.add(:base, :invalid_target)
    end

    def assignable_sprint?(sprint)
      Sprint.assignable(project:, user:).exists?(id: sprint.id)
    end
  end
end
