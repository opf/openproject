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

RSpec.shared_examples "mail server contract" do
  include_context "ModelContract shared context"

  let(:current_user) { build_stubbed(:admin) }
  let(:mail_server) do
    build_stubbed(:itsm_mail_server, protocol:, host:, name:, encryption:, port:)
  end

  let(:protocol) { :imap }
  let(:host) { "mail.me" }
  let(:name) { "Mail server" }
  let(:encryption) { :tls }
  let(:port) { 993 }

  it_behaves_like "contract is valid for active admins and invalid for regular users"

  context "if port is outside the valid range" do
    let(:port) { 120_000 }

    it_behaves_like "contract is invalid", port: :in
  end

  context "if name is too long" do
    let(:name) { "OH" * 128 }

    it_behaves_like "contract is invalid", name: :too_long
  end

  describe "#host" do
    context "if host is defined with trailing dot" do
      let(:host) { "mail.me." }

      it_behaves_like "contract is valid"
    end

    context "if host is not a valid host name" do
      let(:host) { "m_ail.me" }

      it_behaves_like "contract is invalid", host: :invalid
    end

    context "if host is a valid IPv4" do
      let(:host) { "127.0.0.1" }

      it_behaves_like "contract is valid"
    end

    context "if host is a valid IPv6" do
      let(:host) { "2001:db8:85a3:8d3:1319:8a2e:370:7348" }

      it_behaves_like "contract is valid"
    end

    context "if host is not a valid IPv4" do
      let(:host) { "257.0.0.1" }

      it_behaves_like "contract is invalid", host: :invalid
    end

    context "if host is defined as an IPv6 with enclosing square brackets" do
      let(:host) { "[2001:db8:85a3:8d3:1319:8a2e:370:7348]" }

      it_behaves_like "contract is invalid", host: :invalid
    end
  end

  context "if encryption is not set to a valid value" do
    let(:encryption) { :super_safe }

    it_behaves_like "contract is invalid", encryption: :inclusion
  end

  describe "uniqueness of server names" do
    let(:other_server) { create(:itsm_mail_server, :imap) }

    context "if another mail server with the same name and protocol exists" do
      let(:name) { other_server.name }
      let(:protocol) { :imap }

      it_behaves_like "contract is invalid", name: :taken
    end

    context "if another mail server with the same name but different protocol exists" do
      let(:name) { other_server.name }
      let(:protocol) { :smtp }

      it_behaves_like "contract is valid"
    end
  end

  context "if mandatory values are unset" do
    let(:protocol) { nil }
    let(:encryption) { nil }
    let(:host) { nil }
    let(:port) { nil }
    let(:name) { nil }

    it_behaves_like "contract is invalid",
                    name: :blank,
                    protocol: :inclusion,
                    encryption: :inclusion,
                    host: :blank,
                    port: :not_a_number
  end

  context "if protocol is SMTP" do
    let(:protocol) { :smtp }

    it_behaves_like "contract is valid"
  end

  context "if protocol is not set to a valid value" do
    let(:protocol) { :pop3 }

    it_behaves_like "contract is invalid", protocol: :inclusion
  end
end
