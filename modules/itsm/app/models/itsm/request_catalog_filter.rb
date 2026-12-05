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

module ITSM
  class RequestCatalogFilter
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :q, :string, default: ""
    attribute :project_id, :string
    attribute :type_id, :string
    attribute :sort, :string

    def apply(forms)
      query = q.to_s.strip.downcase
      matches = forms.select { |form| matches?(form, query) }
      sort == "newest" ? matches.sort_by { |form| [form.created_at, form.id] }.reverse : matches
    end

    private

    def matches?(form, query)
      (project_id.blank? || project_id == form.project_id.to_s) &&
        (type_id.blank? || type_id == form.type_id.to_s) &&
        matches_text?(form, query)
    end

    def matches_text?(form, query)
      [form.name, form.summary].any? { |text| text.to_s.downcase.include?(query) }
    end
  end
end
