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

module MeetingAgendaItems
  module Concerns
    module CopyAttachments
      private

      def copy_attachments_from_meeting(agenda_item, source_meeting_id)
        rewrite_attachment_references(agenda_item, source_meeting_id)
        agenda_item.save! if agenda_item.changed?

        agenda_item.outcomes.each do |outcome|
          rewrite_attachment_references(outcome, source_meeting_id, target_meeting: agenda_item.meeting)
          outcome.save!(validate: !outcome.deleted_work_package?) if outcome.changed?
        end
      end

      def rewrite_attachment_references(record, source_meeting_id, target_meeting: record.meeting)
        return if record.notes.blank?
        return if target_meeting.id == source_meeting_id

        source_meeting = Meeting.find(source_meeting_id)
        source_meeting.attachments.each do |attachment|
          next unless record.notes.include?("/attachments/#{attachment.id}/")

          target = existing_copy(attachment, target_meeting) || copy_attachment(attachment, target_meeting)
          replace_reference(record, attachment, target) if target
        end
      end

      def replace_reference(record, source_attachment, target_attachment)
        record.notes = record.notes.gsub(
          "/api/v3/attachments/#{source_attachment.id}/content",
          "/api/v3/attachments/#{target_attachment.id}/content"
        )
      end

      def existing_copy(source_attachment, target_meeting)
        return if source_attachment.digest.blank?

        target_meeting.attachments.find_by(digest: source_attachment.digest,
                                           filename: source_attachment.read_attribute(:filename))
      end

      def copy_attachment(source_attachment, target_meeting)
        copy = build_copy(source_attachment, target_meeting)
        source_attachment.file.copy_to(copy)
        return copy if copy.save

        Rails.logger.error { "Attachment ##{source_attachment.id} could not be copied: #{copy.errors.full_messages}" }
        nil
      rescue StandardError => e
        Rails.logger.error { "Failed to copy attachment ##{source_attachment.id} to #{target_meeting}: #{e}" }
        nil
      end

      def build_copy(source_attachment, target_meeting)
        Attachment.new(
          source_attachment
            .dup
            .attributes
            .except("file")
            .merge("author_id" => user.id, "container_id" => target_meeting.id)
        )
      end
    end
  end
end
