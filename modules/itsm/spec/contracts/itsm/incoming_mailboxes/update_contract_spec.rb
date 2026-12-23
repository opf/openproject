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

RSpec.describe ITSM::IncomingMailboxes::UpdateContract, :check_errors_i18n do
  let(:contract) { described_class.new(mailbox, current_user) }

  it_behaves_like "incoming mailbox contract" do
    context "if project was changed" do
      before do
        mailbox.project = build_stubbed(:project)
      end

      it_behaves_like "contract is invalid", project_id: :error_readonly
    end

    context "if mail server was changed" do
      before do
        mailbox.mail_server = build_stubbed(:itsm_mail_server, :imap)
      end

      it_behaves_like "contract is invalid", mail_server_id: :error_readonly
    end
  end
end
