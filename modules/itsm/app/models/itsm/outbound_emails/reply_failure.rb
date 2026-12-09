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
    class ReplyFailure
      SMTP_ANSWER = /\A(?<reply>\d{3})[ -](?:(?<status>\d\.\d{1,3}\.\d{1,3})\b)?/
      ADDRESS = /[\w.+-]+@[\w-]+(?:\.[\w-]+)+/

      def self.reason(error_message) = new(error_message).reason

      def initialize(error_message)
        @error_message = error_message.to_s.strip
      end

      def reason
        return if error_message.empty?

        I18n.t(key, scope: "itsm.reply_channel.delivery.reasons", address:)
      end

      private

      attr_reader :error_message

      def key
        case error_message
        in "not_available" then :not_available
        in "not_delivered" then :blocked
        in "unexpected_error" | "invalid" then :unexpected
        in SMTP_ANSWER then answer_key(SMTP_ANSWER.match(error_message))
        else :mailbox
        end
      end

      # Enhanced status codes (RFC 3463) say more than the reply code, so they come first.
      def answer_key(answer)
        case [answer[:status], answer[:reply]]
        in [/\A\d\.1\./, _] | [nil, "550" | "553"] then rejected_address_key
        in [/\A\d\.(2\.3|3\.4)\z/, _] | [nil, "552"] then :too_large
        in [/\A\d\.7\./, _] | [nil, "530" | "535"] then :mailbox
        else :unexpected
        end
      end

      def rejected_address_key = address ? :address_rejected : :address_rejected_unnamed

      def address = error_message[ADDRESS]
    end
  end
end
