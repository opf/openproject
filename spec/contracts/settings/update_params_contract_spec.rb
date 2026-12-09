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
require "contracts/shared/model_contract_shared_context"

RSpec.describe Settings::UpdateParamsContract do
  include_context "ModelContract shared context"

  let(:current_user) { build_stubbed(:admin) }
  let(:params) { { journal_aggregation_time_minutes: "5" } }
  let(:contract) do
    described_class.new(nil, current_user, params:)
  end

  it_behaves_like "contract is valid for active admins and invalid for regular users"

  describe "journal_aggregation_time_minutes validation" do
    [0, 5, 120].each do |valid_value|
      context "with value #{valid_value}" do
        let(:params) { { journal_aggregation_time_minutes: valid_value.to_s } }

        it_behaves_like "contract is valid"
      end
    end

    [121, 9_999_999, -1].each do |invalid_value|
      context "with value #{invalid_value}" do
        let(:params) { { journal_aggregation_time_minutes: invalid_value.to_s } }

        it_behaves_like "contract is invalid", base: :journal_aggregation_time_minutes_is_out_of_bounds
      end
    end

    context "when not present in params" do
      let(:params) { {} }

      it_behaves_like "contract is valid"
    end
  end

  describe "ai_text_assistant_thinking validation", with_ee: %i[text_assistant], with_flag: { ai_text_actions: true } do
    let(:gateway) { instance_double(AI::TextTransforms::Gateway) }
    let(:params) { { ai_text_assistant_thinking: "low" } }

    before do
      allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)
      allow(gateway).to receive(:check_thinking).and_return(check)
    end

    context "when the gateway accepts the value" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :accepted, reason: nil) }

      it_behaves_like "contract is valid"
    end

    context "when the gateway rejects the value" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it_behaves_like "contract is invalid", base: :ai_text_assistant_thinking_rejected
    end

    context "when the gateway cannot tell" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :inconclusive, reason: "timeout_error") }

      it_behaves_like "contract is invalid", base: :ai_text_assistant_thinking_unchecked
    end

    context "when the server does not offer the model" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :inconclusive, reason: "http_404") }

      it_behaves_like "contract is invalid", base: :ai_text_assistant_model_not_offered
    end

    context "when the server fails for a reason without its own message" do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :inconclusive, reason: "http_502") }

      it "says that the answer was not clear" do
        contract.validate

        expect(contract.errors.full_messages)
          .to include("The thinking value could not be tested because the LLM server did not give a clear answer.")
      end
    end

    context "when the value is the one already stored", with_settings: { ai_text_assistant_thinking: "low" } do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it "is not tested again" do
        contract.validate

        expect(gateway).not_to have_received(:check_thinking)
      end
    end

    context "when the text assistant is not available", with_ee: false do
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :accepted, reason: nil) }

      it_behaves_like "contract is invalid", base: :ai_text_assistant_unavailable
    end

    context "when the setting is not part of the params" do
      let(:params) { {} }
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

      it_behaves_like "contract is valid"
    end
  end

  describe "password_login validation" do
    context "when password login remains available to everyone" do
      let(:params) { { password_login: Users::PasswordLogin::ALL } }

      it_behaves_like "contract is valid"
    end

    context "when password login is restricted without an available SSO provider" do
      let(:params) { { password_login: Users::PasswordLogin::EXCEPT_SSO } }

      it_behaves_like "contract is invalid", base: :password_login_requires_sso_provider
    end

    context "when password login is restricted with an available SSO provider" do
      let!(:provider) { create(:oidc_provider) }
      let(:params) { { password_login: Users::PasswordLogin::EXCEPT_SSO } }

      it_behaves_like "contract is valid"
    end
  end
end
