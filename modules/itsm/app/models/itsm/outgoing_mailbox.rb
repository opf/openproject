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
  class OutgoingMailbox < ApplicationRecord
    include Mailbox

    PROTOCOL = "smtp"

    belongs_to :mail_server, class_name: "ITSM::MailServer", inverse_of: :outgoing_mailboxes, optional: false

    normalizes :sender_email, with: EmailAddress::NORMALIZE

    validates :sender_email, presence: true, email: { allow_blank: true }

    def self.first_of(project) = includes(:mail_server).order(:id).find_by(project:)

    def sender_domain = sender_email.split("@").last

    def smtp_settings(addresses)
      encryption = mail_server.tls? ? { tls: true } : { enable_starttls: :always }

      {
        addresses:,
        tls_hostname: mail_server.host,
        port: mail_server.port,
        user_name: username,
        password:,
        authentication: :plain,
        open_timeout: MailServer::TIMEOUT,
        read_timeout: MailServer::TIMEOUT
      }.merge(encryption)
    end
  end
end
