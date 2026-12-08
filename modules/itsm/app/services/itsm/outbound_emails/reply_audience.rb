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

      def highlight = :external

      def confirmation
        Confirmation.new(
          title: I18n.t("itsm.reply_audience.confirmation_title"),
          description: I18n.t("itsm.reply_audience.confirmation_description"),
          button_text: I18n.t("itsm.reply_audience.confirmation_button_text")
        )
      end

      def available?(work_package:, user:)
        ReplyAvailability.new(work_package:, user:).available?
      end

      def deliver(journal)
        return unless available?(work_package: journal.journable, user: journal.user)

        SendReplyService.new.call(journal:, queue_only: true).on_success { SendReplyJob.perform_later(journal) }
      end

      def delivery(journal)
        return unless ITSM.helpdesk_available?

        case reply_statuses(journal.journable_id)[journal.id]
        in "queued" then delivery_in(:pending, :clock)
        in "sent" then delivery_in(:delivered, icon)
        in "failed" then delivery_in(:failed, :alert)
        in nil then nil
        end
      end

      def delivery_changed_journal_ids(work_package:, since:)
        return [] unless ITSM.helpdesk_available?

        replies(work_package.id).where("itsm_email_messages.updated_at > ?", since).pluck(:journal_id)
      end

      private

      def delivery_in(state, icon)
        WorkPackages::CommentDelivery.new(state:, icon:, label: I18n.t("itsm.reply_audience.delivery.#{state}"))
      end

      def reply_statuses(work_package_id)
        RequestStore.fetch(:"itsm_reply_statuses_#{work_package_id}") do
          replies(work_package_id).pluck(:journal_id, :status).to_h
        end
      end

      def replies(work_package_id)
        EmailMessage
          .outbound
          .joins(:thread)
          .where(itsm_email_threads: { work_package_id: })
          .where.not(journal_id: nil)
      end
    end
  end
end
