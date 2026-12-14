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
  class IncomingMailbox < ApplicationRecord
    include Mailbox

    PROTOCOL = "imap"
    RETRY_INTERVAL = 15.minutes
    MAX_RETRY_INTERVAL = 6.hours

    belongs_to :mail_server, class_name: "ITSM::MailServer", inverse_of: :incoming_mailboxes, optional: false

    scope :active, -> { where(active: true) }
    scope :fetchable, -> { active.where(project: Project.active.has_module(:helpdesk)) }
    scope :due_for_fetch, -> { fetchable.where(next_fetch_at: [nil, ..Time.current]) }
    scope :receiving_for, ->(project) { active.where(project:).order(:id) }

    validates :username, uniqueness: { scope: :mail_server_id, case_sensitive: false }
    validates :email, uniqueness: true, email: { allow_blank: true }

    def addresses = [email, *aliases]
  end
end
