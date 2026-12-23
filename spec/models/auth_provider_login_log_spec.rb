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

RSpec.describe AuthProviderLoginLog do
  describe ".record" do
    let!(:provider) { create(:oidc_provider, slug: "keycloak") }

    it "stores the entry for the provider with the given slug" do
      described_class.record(slug: "keycloak", success: false, error_type: :timeout, message: "took too long")

      expect(provider.login_logs.sole).to have_attributes(success: false, error_type: "timeout", message: "took too long")
    end

    it "truncates long messages" do
      described_class.record(slug: "keycloak", success: false, message: "x" * 5000)

      expect(provider.login_logs.sole.message.length).to eq described_class::MESSAGE_LIMIT
    end

    it "logs instead of raising when the entry cannot be stored" do
      error = ActiveRecord::StatementInvalid.new("connection lost")
      allow(described_class).to receive(:create!).and_raise(error)
      allow(OpenProject.logger).to receive(:error)

      expect { described_class.record(slug: "keycloak", success: true) }.not_to raise_error
      expect(OpenProject.logger).to have_received(:error)
        .with("Failed to record login for auth provider keycloak", exception: error)
    end

    it "stores nothing when the login log is turned off",
       with_config: { auth_provider_login_log_retention_seconds: 0 } do
      expect { described_class.record(slug: "keycloak", success: true) }
        .not_to change(described_class, :count)
    end

    it "ignores unknown providers" do
      expect { described_class.record(slug: "developer", success: true) }
        .not_to change(described_class, :count)
    end
  end
end
