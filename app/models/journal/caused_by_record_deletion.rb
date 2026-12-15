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
  def initialize(ids, names)
    super(self.class::TYPE, ids_key => ids, names_key => names)
  end

  # Records deleted in quick succession by the same user are merged into the same cause
  def merge_into(predecessor_cause)
    return unless predecessor_cause["type"] == type

    merged = names_by_id(predecessor_cause).merge(names_by_id(to_hash))

    self.class.new(ids_key.to_sym => merged.keys, names_key.to_sym => merged.values)
  end

  private

  def ids_key
    "#{self.class::KEY_PREFIX}_ids"
  end

  def names_key
    "#{self.class::KEY_PREFIX}_names"
  end

  def names_by_id(cause)
    cause[ids_key].zip(cause[names_key]).to_h
  end
end
