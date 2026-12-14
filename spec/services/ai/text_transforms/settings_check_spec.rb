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

RSpec.describe AI::TextTransforms::SettingsCheck do
  subject(:settings_check) { described_class.new(gateway:) }

  let(:gateway) { instance_double(AI::TextTransforms::Gateway, check_thinking: check) }
  let(:check) { check_with(:accepted) }

  def check_with(state, reason = nil) = AI::TextTransforms::Gateway::ThinkingCheck.new(state:, reason:)

  describe "#thinking_error" do
    context "when the model accepts the value" do
      let(:check) { check_with(:accepted) }

      it { expect(settings_check.thinking_error("low")).to be_nil }
    end

    context "when the model refuses the value" do
      let(:check) { check_with(:rejected, :refused) }

      it { expect(settings_check.thinking_error("low")).to eq([:ai_text_assistant_thinking_rejected, {}]) }
    end

    context "when the server does not offer the model" do
      let(:check) { check_with(:inconclusive, "http_404") }

      it "blames the model, not the value" do
        expect(settings_check.thinking_error("low")).to eq([:ai_text_assistant_model_not_offered, {}])
      end
    end

    context "when the server gives no clear answer" do
      let(:check) { check_with(:inconclusive, "timeout_error") }

      it "names the reason" do
        key, options = settings_check.thinking_error("low")

        expect(settings_check.message(key, options))
          .to eq("The thinking value could not be tested because the LLM server did not answer in time.")
      end
    end
  end

  describe "#thinking_retest_error" do
    let(:check) { check_with(:rejected, :refused) }

    before do
      allow(gateway).to receive(:thinking_options)
        .and_return(AI::TextTransforms::Gateway::ThinkingOptions.new(kind:, choices: []))
    end

    context "with a model whose thinking controls are unknown" do
      let(:kind) { :free_text }

      it "tests the value" do
        expect(settings_check.thinking_retest_error("low")).to eq([:ai_text_assistant_thinking_rejected, {}])
      end
    end

    %i[select unsupported].each do |known_kind|
      context "with a #{known_kind} model" do
        let(:kind) { known_kind }

        it "does not test the value, as the model applies one it does not offer as off" do
          expect(settings_check.thinking_retest_error("low")).to be_nil
          expect(gateway).not_to have_received(:check_thinking)
        end
      end
    end
  end

  describe "#temperature_error" do
    let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 1.0) }

    before do
      allow(gateway).to receive_messages(temperature_options: options, check_temperature: check)
    end

    it "accepts a blank value" do
      expect(settings_check.temperature_error("")).to be_nil
    end

    it "rejects what is not a finite number" do
      expect(settings_check.temperature_error("1e400")).to eq([:ai_text_assistant_temperature_not_a_number, {}])
    end

    it "rejects a negative number" do
      expect(settings_check.temperature_error("-1")).to eq([:ai_text_assistant_temperature_negative, {}])
    end

    it "rejects a number outside the range of the model" do
      expect(settings_check.temperature_error("1.5"))
        .to eq([:ai_text_assistant_temperature_out_of_range, { min: 0.0, max: 1.0 }])
    end

    context "when the model is unknown to the registry" do
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :free_text, min: 0.0, max: nil) }
      let(:check) { check_with(:inconclusive, "http_404") }

      it "blames the model when the server does not offer it" do
        expect(settings_check.temperature_error("0.5")).to eq([:ai_text_assistant_model_not_offered, {}])
        expect(gateway).to have_received(:check_temperature).with(0.5)
      end

      it "tests the value with a thinking value about to be saved" do
        settings_check.temperature_error("0.5", thinking: "high")

        expect(gateway).to have_received(:check_temperature).with(0.5, thinking: "high")
      end
    end
  end

  describe "#temperature_retest_error" do
    let(:check) { check_with(:rejected, :refused) }

    before do
      allow(gateway).to receive_messages(temperature_options: options, check_temperature: check)
    end

    context "with a model the registry does not know" do
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :free_text, min: 0.0, max: nil) }

      it "tests the value" do
        expect(settings_check.temperature_retest_error("0.5")).to eq([:ai_text_assistant_temperature_rejected, {}])
      end
    end

    context "with a model the registry knows" do
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :range, min: 0.0, max: 1.0) }

      it "does not test the value, as a request sends the nearest bound" do
        expect(settings_check.temperature_retest_error("1.5")).to be_nil
      end
    end

    context "with a model that takes no temperature" do
      let(:options) { AI::TextTransforms::Gateway::TemperatureOptions.new(kind: :unsupported, min: nil, max: nil) }

      it "does not test the value, as a request leaves it out" do
        expect(settings_check.temperature_retest_error("0.5")).to be_nil
      end
    end
  end
end
