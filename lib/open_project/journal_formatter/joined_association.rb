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

class OpenProject::JournalFormatter::JoinedAssociation < JournalFormatter::NamedAssociation
  def render(key, values, options = { html: true })
    return if only_deleted_records_removed?(values)

    super
  end

  private

  def deletion_cause_class
    nil
  end

  def only_deleted_records_removed?(values)
    cause_class = deletion_cause_class
    return false if cause_class.nil? || @journal.cause_type != cause_class::TYPE

    old_ids, new_ids = values.map { |value| value.to_s.split(",").map(&:to_i) }
    removed = old_ids - new_ids

    (new_ids - old_ids).empty? && removed.any? && (removed - deleted_ids(cause_class)).empty?
  end

  def deleted_ids(cause_class)
    Array(@journal.cause["#{cause_class::KEY_PREFIX}_ids"]).map(&:to_i)
  end

  def format_values(values, key)
    klass = class_from_field(key)

    values.map do |value|
      next if value.blank? || klass.nil?

      value.to_s.split(",")
           .map { |id| name_or_placeholder(associated_object(klass, id.to_i)) }
           .join(", ")
    end
  end
end
