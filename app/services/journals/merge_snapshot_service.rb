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

# Merges the current state of a journable into existing journal data snapshots.
#
# This is used when changes should not create a new journal entry, but instead
# be "absorbed" into existing journals.
#
# The service updates the journal data records (e.g., work_package_journals)
# to reflect the current state of the journable, without creating a new journal.
#
# Modes:
#   :from_first - Updates ALL existing journals (from first to last)
#   :last       - Updates only the last journal
module Journals
  class MergeSnapshotService
    attr_reader :journable, :target

    # @param journable [ApplicationRecord] The journable object (e.g., WorkPackage)
    # @param target [Symbol] Which journals to merge into (:from_first or :last)
    def initialize(journable, target:)
      @journable = journable
      @target = target
    end

    def call
      journals = target_journals
      return ServiceResult.failure(message: "No journal found to merge into") if journals.empty?

      update_snapshots(journals)

      ServiceResult.success
    end

    private

    def target_journals
      case target
      when :from_first
        journable.journals.to_a
      when :last
        [journable.journals.order(version: :desc).first].compact
      else
        []
      end
    end

    def update_snapshots(journals)
      data_class = journable.class.journal_class
      attributes = snapshot_attributes
      data_ids = journals.map(&:data_id)

      data_class.where(id: data_ids).update_all(attributes)
    end

    def snapshot_attributes
      journable.journaled_columns_names.index_with do |column|
        journable.send(column)
      end
    end
  end
end
