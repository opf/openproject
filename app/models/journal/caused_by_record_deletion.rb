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

class Journal::CausedByRecordDeletion < CauseOfChange::Base
  def self.ids_key
    "#{self::KEY_PREFIX}_ids"
  end

  def self.names_key
    "#{self::KEY_PREFIX}_names"
  end

  def initialize(ids, names)
    super(self.class::TYPE, self.class.ids_key => ids, self.class.names_key => names)
  end

  def identity_hash
    to_hash.slice("type", self.class.ids_key)
  end

  def merge_into(predecessor_cause)
    return unless predecessor_cause["type"] == type

    merged = names_by_id(predecessor_cause).merge(names_by_id(to_hash))

    self.class.new(self.class.ids_key.to_sym => merged.keys, self.class.names_key.to_sym => merged.values)
  end

  private

  def names_by_id(cause)
    cause[self.class.ids_key].zip(cause[self.class.names_key]).to_h
  end
end
