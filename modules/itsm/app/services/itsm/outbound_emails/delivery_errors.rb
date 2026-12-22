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
    # How to deal with each error code of an outbound email. Its message is an error of ITSM::EmailMessage.
    module DeliveryErrors
      Handling = Data.define(:reason, :retried, :resendable) do
        def initialize(reason:, retried: false, resendable: true) = super
      end

      ALL = {
        address_not_allowed: Handling.new(reason: :mailbox),
        delivery_failed: Handling.new(reason: :mailbox, retried: true),
        delivery_rejected: Handling.new(reason: :unexpected),
        invalid: Handling.new(reason: :unexpected),
        message_refused: Handling.new(reason: :mailbox),
        message_too_large: Handling.new(reason: :message_too_large, resendable: false),
        no_outgoing_mailbox: Handling.new(reason: :mailbox),
        not_available: Handling.new(reason: :not_available),
        not_delivered: Handling.new(reason: :not_delivered),
        recipient_rejected: Handling.new(reason: :recipient_rejected, resendable: false),
        unexpected_error: Handling.new(reason: :unexpected),
        unreachable: Handling.new(reason: :mailbox, retried: true)
      }.freeze

      def self.of(code) = ALL.fetch(code.to_sym) { ALL.fetch(:unexpected_error) }
    end
  end
end
