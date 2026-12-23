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

# This file is part of the acts_as_journalized plugin for the redMine
# project management software
#
# Copyright (C) 2010  Finn GmbH, http://finn.de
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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.

module Acts::Journalized
  module SaveHooks
    def self.included(base)
      base.class_eval do
        after_save :save_journals

        attr_accessor :journal_notes, :journal_user, :journal_internal, :journal_cause, :journal_skip_aggregation
      end
    end

    def save_journals
      return true if update_snapshots_silently

      with_ensured_journal_attributes do
        create_journal_and_notify
      end
    end

    def touch_and_save_journals
      update_column(:updated_at, Time.current)
      save_journals
    end

    def add_journal(user: User.current, notes: "", internal: false, cause: CauseOfChange::NoCause.new)
      self.journal_user ||= user
      self.journal_notes ||= notes
      self.journal_cause ||= cause
      self.journal_internal ||= internal
    end

    private

    def update_snapshots_silently
      snapshot_ids = case Journal::SilentUpdateConfiguration.value
                     when :all_snapshots
                       journals.pluck(:data_id)
                     when :last_snapshot
                       journals.order(version: :desc).limit(1).pluck(:data_id)
                     end
      return false if snapshot_ids.blank?

      attributes = journaled_columns_names.index_with { |column| send(column) }
      self.class.journal_class.where(id: snapshot_ids).update_all(attributes)

      true
    end

    def create_journal_and_notify
      create_call = Journals::CreateService
                      .new(self, @journal_user)
                      .call(notes: @journal_notes,
                            internal: @journal_internal,
                            cause: @journal_cause,
                            skip_aggregation: @journal_skip_aggregation)

      if create_call.success? && create_call.result
        OpenProject::Notifications.send(OpenProject::Events::JOURNAL_CREATED,
                                        changes: previous_changes,
                                        journal: create_call.result,
                                        send_notification: Journal::NotificationConfiguration.enabled?,
                                        trigger_callbacks: Journal::EventConfiguration.enabled?)
      end

      create_call.success?
    end

    def with_ensured_journal_attributes
      self.journal_user ||= User.current
      self.journal_notes ||= ""
      self.journal_cause ||= CauseOfChange::NoCause.new
      self.journal_internal ||= false

      yield
    ensure
      self.journal_user = nil
      self.journal_notes = nil
      self.journal_cause = nil
      self.journal_internal = nil
      self.journal_skip_aggregation = nil
    end
  end
end
