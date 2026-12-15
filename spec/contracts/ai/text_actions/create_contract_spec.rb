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

RSpec.describe AI::TextActions::CreateContract do
  include_context "ModelContract shared context"

  let(:current_user) { build_stubbed(:admin) }
  let(:text_action) { build(:ai_text_action, temperature:) }
  let(:contract) { described_class.new(text_action, current_user) }
  let(:gateway) { instance_double(AI::TextTransforms::Gateway) }
  let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 1.0) }
  let(:temperature) { 0.5 }

  before do
    allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)
    allow(gateway).to receive(:temperature_options).and_return(options)
  end

  describe "temperature" do
    context "when it is within the range of the model" do
      it_behaves_like "contract is valid"
    end

    context "when it is not set" do
      let(:temperature) { nil }

      it_behaves_like "contract is valid"
    end

    context "when it is above the range" do
      let(:temperature) { 1.5 }

      it_behaves_like "contract is invalid", temperature: :out_of_range
    end

    context "when the model takes no custom temperature" do
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :unsupported, min: nil, max: nil) }

      it_behaves_like "contract is invalid", temperature: :not_allowed
    end

    context "when the stored temperature is not touched and the model takes none now" do
      let(:text_action) { create(:ai_text_action, temperature: 0.5).tap { |action| action.label = "Renamed" } }
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :unsupported, min: nil, max: nil) }

      it_behaves_like "contract is valid"
    end

    context "when the model is unknown to the registry" do
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :free_text, min: 0.0, max: nil) }
      let(:temperature) { 3 }
      let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :accepted, reason: nil) }

      before { allow(gateway).to receive(:check_temperature).with(3.0).and_return(check) }

      context "and the test request accepts the value" do
        it_behaves_like "contract is valid"
      end

      context "and the test request rejects it" do
        let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :rejected, reason: :refused) }

        it_behaves_like "contract is invalid", temperature: :rejected
      end

      context "and the test request gets no answer" do
        let(:check) { AI::TextTransforms::Gateway::ThinkingCheck.new(state: :inconclusive, reason: "timeout_error") }

        it_behaves_like "contract is invalid", temperature: :unchecked

        it "names the reason" do
          contract.validate

          expect(contract.errors.full_messages)
            .to include("Temperature could not be tested because the LLM server did not answer in time.")
        end
      end
    end

    context "when no model is available to ask" do
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :unavailable, min: nil, max: nil) }
      let(:temperature) { 5 }

      it_behaves_like "contract is valid"
    end
  end
end
