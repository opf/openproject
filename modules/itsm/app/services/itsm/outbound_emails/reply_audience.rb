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
  module OutboundEmails
    class ReplyAudience < WorkPackages::CommentAudience
      def key = "email_reply"

      def label = I18n.t("itsm.reply_audience.label")

      def description = I18n.t("itsm.reply_audience.description")

      def icon = :"op-mail-sent"

      def highlight = :delivered

      def confirmation
        Confirmation.new(
          title: I18n.t("itsm.reply_audience.confirmation_title"),
          description: I18n.t("itsm.reply_audience.confirmation_description"),
          button_text: I18n.t("itsm.reply_audience.confirmation_button_text")
        )
      end

      def delivered_label = I18n.t("itsm.reply_audience.delivered_label")

      def available?(work_package:, user:)
        ReplyAvailability.new(work_package:, user:).available?
      end

      def deliver(journal)
        return unless available?(work_package: journal.journable, user: journal.user)

        SendReplyService.new.call(journal:)
      end

      def delivered?(journal)
        return false unless ITSM.helpdesk_available?

        replied_journal_ids(journal.journable_id).include?(journal.id)
      end

      private

      def replied_journal_ids(work_package_id)
        RequestStore.fetch(:"itsm_replied_journal_ids_#{work_package_id}") do
          EmailMessage
            .outbound
            .joins(:thread)
            .where(itsm_email_threads: { work_package_id: })
            .where.not(journal_id: nil)
            .pluck(:journal_id)
            .to_set
        end
      end
    end
  end
end
