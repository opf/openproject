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

class Queries::Sprints::Filters::StatusFilter < Queries::Sprints::Filters::SprintFilter
  def allowed_values
    Sprint.statuses.map do |key, value|
      [I18n.t(:"activerecord.attributes.sprint.statuses.#{key}"), value]
    end
  end

  def type
    :list
  end

  def apply_to(query_scope)
    statuses = values & Sprint.statuses.keys
    matching = statuses.map { Sprint.public_send(it) }.reduce(:or)

    if operator == "!"
      matching ? query_scope.merge(matching.invert_where) : query_scope
    else
      matching ? query_scope.merge(matching) : query_scope.none
    end
  end
end
