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

require_relative "../../spec_helper"

RSpec.describe Users::RevokePasswordSessionsService,
               with_settings: {
                 plugin_openproject_two_factor_authentication: {
                   active_strategies: [:developer],
                   allow_remember_for_days: 30
                 }
               } do
  shared_let(:user) { create(:user, password: "AdminAdmin42", password_confirmation: "AdminAdmin42") }
  shared_let(:other_user) { create(:user) }

  let!(:api_token) { create(:api_token, user:) }

  let(:new_password) { "SoreThroat33" }

  before do
    2.times { TwoFactorAuthentication::RememberedAuthToken.create_and_return_value(user) }
    TwoFactorAuthentication::RememberedAuthToken.create_and_return_value(other_user)
  end

  shared_examples "revokes the remembered 2FA devices" do
    it "deletes all remember tokens of the user only" do
      expect(result).to be_success

      expect(TwoFactorAuthentication::RememberedAuthToken.where(user:)).to be_empty
      expect(TwoFactorAuthentication::RememberedAuthToken.where(user: other_user)).to exist
      expect(Token::API.where(user:)).to contain_exactly(api_token)
    end
  end

  describe ".call!" do
    subject(:result) do
      described_class.call!(user:)
      ServiceResult.success
    end

    it_behaves_like "revokes the remembered 2FA devices"
  end

  context "when users change their own password" do
    subject(:result) do
      Users::ChangePasswordService
        .new(current_user: user, session: nil)
        .call(new_password:, new_password_confirmation: new_password)
    end

    it_behaves_like "revokes the remembered 2FA devices"
  end

  context "when an admin sets a new password" do
    let(:admin) { create(:admin) }

    subject(:result) do
      Users::UpdateService
        .new(model: user, user: admin)
        .call(password: new_password, password_confirmation: new_password)
    end

    it_behaves_like "revokes the remembered 2FA devices"
  end

  context "when the password change fails" do
    subject(:result) do
      Users::ChangePasswordService
        .new(current_user: user, session: nil)
        .call(new_password:, new_password_confirmation: "mismatch")
    end

    it "keeps the remember tokens" do
      expect(result).not_to be_success
      expect(TwoFactorAuthentication::RememberedAuthToken.where(user:).count).to eq(2)
    end
  end
end
