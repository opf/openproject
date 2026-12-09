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

class CustomValue::HierarchyStrategy < CustomValue::ARObjectStrategy
  def formatted_value
    return "" if value.blank?

    item = cached_ar_object

    if item
      item.to_s
    else
      "#{value} #{I18n.t(:label_not_found)}"
    end
  end

  def validate_type_of_value
    return :invalid unless ar_class.exists?(id: value)

    :inclusion if ar_object(value).nil? || !usable_in_project?
  end

  private

  def ar_class
    CustomField::Hierarchy::Item
  end

  def ar_object(value)
    custom_field.hierarchy_root.descendants.find_by(id: value)
  end

  def cache_key
    :"#{super}_of_custom_field_#{custom_field.id}"
  end
end
