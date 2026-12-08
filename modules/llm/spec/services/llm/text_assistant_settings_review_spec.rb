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

RSpec.describe Llm::TextAssistantSettingsReview do
  subject(:review) { described_class.new(connection: provider, model_id:) }

  let(:provider) { create(:inference_provider) }
  let(:model_id) { "gpt-4.1" }
  let(:default_temperature) { I18n.t(:setting_ai_text_assistant_temperature) }

  def action_name(label) = I18n.t("llm.text_assistant_settings.action_temperature", action: label)

  describe "#unfit" do
    context "with a temperature outside the range of the provider", with_settings: { ai_text_assistant_temperature: "1.5" } do
      let(:provider) { create(:inference_provider, api_format: "anthropic") }
      let(:model_id) { "claude-sonnet-4-5" }

      it "names the default temperature" do
        expect(review.unfit).to contain_exactly(default_temperature)
      end
    end

    context "with a temperature within the range", with_settings: { ai_text_assistant_temperature: "0.5" } do
      it "names nothing" do
        expect(review.unfit).to be_empty
      end
    end

    it "names an active action with a temperature outside the range and leaves out an inactive one" do
      create(:ai_text_action, label: "Shorten", temperature: 2.5)
      create(:ai_text_action, label: "Paused", temperature: 2.5, active: false)

      expect(review.unfit).to contain_exactly(action_name("Shorten"))
    end

    context "with a model that takes no custom temperature", with_settings: { ai_text_assistant_temperature: "0.5" } do
      let(:model_id) { "gpt-5" }

      it "names nothing, as requests leave the temperature out and its field is disabled" do
        create(:ai_text_action, temperature: 0.2)

        expect(review.unfit).to be_empty
      end
    end

    context "with a thinking value the model does not offer", with_settings: { ai_text_assistant_thinking: "bogus" } do
      let(:model_id) { "gpt-5.1" }

      it "names the thinking effort" do
        expect(review.unfit).to contain_exactly(I18n.t(:setting_ai_text_assistant_thinking))
      end
    end

    context "with a thinking value and a model that cannot think", with_settings: { ai_text_assistant_thinking: "high" } do
      it "names nothing, as requests leave the value out and its field is disabled" do
        expect(review.unfit).to be_empty
      end
    end

    context "with a thinking value and a model nothing is known about", with_settings: { ai_text_assistant_thinking: "bogus" } do
      let(:model_id) { "my-finetune-v3" }

      it "names nothing, as only a request could judge the value" do
        expect(review.unfit).to be_empty
      end
    end
  end

  describe "#muted_by_thinking" do
    context "with a provider that refuses a temperature while the model thinks",
            with_settings: { ai_text_assistant_thinking: "low", ai_text_assistant_temperature: "0.4" } do
      let(:model_id) { "gpt-5.1" }

      it "names the default temperature and the actions with one" do
        create(:ai_text_action, label: "Shorten", temperature: 0.2)

        expect(review.muted_by_thinking).to contain_exactly(default_temperature, action_name("Shorten"))
      end
    end

    context "with thinking off", with_settings: { ai_text_assistant_thinking: "none", ai_text_assistant_temperature: "0.4" } do
      let(:model_id) { "gpt-5.1" }

      it "names nothing" do
        expect(review.muted_by_thinking).to be_empty
      end
    end

    context "with a model nothing is known about",
            with_settings: { ai_text_assistant_thinking: "low", ai_text_assistant_temperature: "0.4" } do
      let(:model_id) { "my-finetune-v3" }

      it "names nothing, as such a model gets both" do
        expect(review.muted_by_thinking).to be_empty
      end
    end
  end

  describe "#unverified?" do
    let(:model_id) { "my-finetune-v3" }

    context "with no value a request would carry", with_settings: { ai_text_assistant_thinking: "" } do
      it { expect(review).not_to be_unverified }
    end

    context "with a temperature only", with_settings: { ai_text_assistant_thinking: "", ai_text_assistant_temperature: "0.4" } do
      it { expect(review).to be_unverified }
    end

    context "with an action temperature only", with_settings: { ai_text_assistant_thinking: "" } do
      it "is unverified" do
        create(:ai_text_action, temperature: 0.4)

        expect(review).to be_unverified
      end
    end

    context "with a known model", with_settings: { ai_text_assistant_thinking: "low", ai_text_assistant_temperature: "0.4" } do
      let(:model_id) { "gpt-5.1" }

      it { expect(review).not_to be_unverified }
    end
  end
end
