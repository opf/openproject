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

class OpenProject::JournalFormatter::Categories < OpenProject::JournalFormatter::JoinedAssociation
  def render(key, values, options = { html: true })
    return if only_deleted_categories_removed?(values)

    super
  end

  private

  def only_deleted_categories_removed?(values)
    return false unless @journal.cause_type == "category_deleted"

    old_ids, new_ids = values.map { |value| value.to_s.split(",").map(&:to_i) }
    added = new_ids - old_ids
    removed = old_ids - new_ids
    deleted_ids = Array(@journal.cause_category_ids).map(&:to_i)
    added.empty? && removed.any? && (removed - deleted_ids).empty?
  end

  def name_or_placeholder(object)
    return I18n.t(:label_deleted_category) if object.nil?

    super
  end

  def label(key)
    if Setting::WorkPackageMultipleCategories.active?
      super
    else
      super("category")
    end
  end
end
