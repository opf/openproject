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

require "spec_helper"
require_module_spec_helper
require_relative "shared_examples"

RSpec.describe ITSM::OutgoingMailboxes::CreateContract, :check_errors_i18n do
  let(:contract) { described_class.new(mailbox, current_user) }

  it_behaves_like "outgoing mailbox contract" do
    context "if mail server has the wrong protocol" do
      let(:mail_server) { build_stubbed(:itsm_mail_server, :imap) }
      let(:mailbox) do
        build_stubbed(:itsm_outgoing_mailbox, mail_server:, project:, username:, password:, sender_name:, sender_email:)
      end

      it_behaves_like "contract is invalid", mail_server: :invalid
    end
  end
end
