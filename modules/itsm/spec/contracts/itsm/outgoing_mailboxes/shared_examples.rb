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
require "contracts/shared/model_contract_shared_context"

RSpec.shared_examples "outgoing mailbox contract" do
  include_context "ModelContract shared context"

  let(:current_user) { build_stubbed(:user) }
  let(:project) { build_stubbed(:project) }
  let(:permissions) { [:manage_helpdesk] }

  let(:mailbox) { build_stubbed(:itsm_outgoing_mailbox, project:, username:, password:, sender_name:, sender_email:) }

  let(:username) { "help desk" }
  let(:password) { "i_am_secret" }
  let(:sender_name) { "Help Desk" }
  let(:sender_email) { "helpdesk@death.star" }

  before do
    mock_permissions_for(current_user) do |mock|
      mock.allow_in_project *permissions, project:
    end
  end

  describe "authorization" do
    context "if current user is an admin" do
      let(:current_user) { build_stubbed(:admin) }

      it_behaves_like "contract is valid"
    end

    context "if current user has the manage_helpdesk permission" do
      it_behaves_like "contract is valid"
    end

    context "if current user has not the manage_helpdesk permission" do
      let(:permissions) { [] }

      it_behaves_like "contract is invalid", base: :error_unauthorized
    end
  end

  context "if mandatory values are unset" do
    let(:username) { nil }
    let(:password) { nil }
    let(:sender_name) { nil }
    let(:sender_email) { nil }

    it_behaves_like "contract is invalid",
                    username: :blank,
                    password: :blank,
                    sender_name: :blank,
                    sender_email: :blank
  end
end
