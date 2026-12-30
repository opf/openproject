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

class SprintExecution < ApplicationRecord
  belongs_to :sprint, inverse_of: :executions
  belongs_to :project

  validates :started_at, presence: true
  validates :completed_at,
            comparison: { greater_than_or_equal_to: :started_at },
            allow_nil: true,
            if: :started_at?
  validates :project_id, uniqueness: { scope: :sprint_id }
  validate :validate_only_one_active_execution, if: -> { project && active? }

  scope :active, -> { where(completed_at: nil) }

  def active? = !completed_at?

  private

  # Leftover sprints, that the project no longer receives, do not count.
  def validate_only_one_active_execution
    others = self.class.active
                       .where(project:, sprint: Sprint.native_to_sprint_source(project))
                       .where.not(sprint_id:)
    return unless others.exists?

    errors.add :status, :only_one_active_sprint_allowed
  end
end
