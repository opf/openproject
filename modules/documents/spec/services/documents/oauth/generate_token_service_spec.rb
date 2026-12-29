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

RSpec.describe Documents::OAuth::GenerateTokenService do
  subject(:service_call) { described_class.new(user:, readonly:).call }

  let(:user) { create(:user) }
  let(:readonly) { false }

  describe "#call" do
    it "creates a new access token" do
      expect { service_call }.to change(Doorkeeper::AccessToken, :count).by(1)
    end

    it "returns a successful service result" do
      result = service_call
      expect(result).to be_success
    end

    it "creates a token that belongs to the provided user" do
      result = service_call
      token = result.result

      expect(token.resource_owner_id).to eq(user.id)
    end

    it "creates a token that grants the read and write documents scopes" do
      token = service_call.result

      expect(token.scopes.to_a).to contain_exactly(OpenProject::Documents::READ_DOCUMENTS_OAUTH_SCOPE,
                                                   OpenProject::Documents::WRITE_DOCUMENTS_OAUTH_SCOPE)
    end

    context "when readonly" do
      let(:readonly) { true }

      it "creates a token that only grants the read documents scope" do
        token = service_call.result

        expect(token.scopes.to_a).to eq([OpenProject::Documents::READ_DOCUMENTS_OAUTH_SCOPE])
      end
    end
  end

  context "with different users" do
    let(:user1) { create(:user) }
    let(:user2) { create(:user) }

    it "creates separate tokens for different users" do
      result1 = described_class.new(user: user1, readonly:).call
      result2 = described_class.new(user: user2, readonly:).call

      expect(result1.result.resource_owner_id).to eq(user1.id)
      expect(result2.result.resource_owner_id).to eq(user2.id)
      expect(result1.result.token).not_to eq(result2.result.token)
    end
  end
end
