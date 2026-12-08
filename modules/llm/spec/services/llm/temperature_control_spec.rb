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

RSpec.describe Llm::TemperatureControl do
  subject(:control) { described_class.new(connection:, model_id:) }

  let(:connection) { create(:inference_provider) }
  let(:chat) { instance_double(RubyLLM::Chat, with_temperature: nil) }

  describe "#options" do
    context "with a model the registry does not know" do
      let(:model_id) { "my-finetune-v3" }

      it "offers any number from zero" do
        expect(control.options).to have_attributes(kind: :free_text, min: 0.0, max: nil)
      end
    end

    context "with an Anthropic model" do
      let(:connection) { create(:inference_provider, api_format: "anthropic") }
      let(:model_id) { "claude-sonnet-4-5" }

      it "uses the range of the provider" do
        expect(control.options).to have_attributes(kind: :range, min: 0.0, max: 1.0)
      end
    end

    context "with a Claude model on Azure" do
      let(:connection) { create(:inference_provider, api_format: "azure") }
      let(:model_id) { "claude-opus-4-5" }

      it "uses the range of Anthropic" do
        expect(control.options).to have_attributes(kind: :range, min: 0.0, max: 1.0)
      end
    end

    context "with a model the registry says takes no custom temperature" do
      let(:model_id) { "gpt-5" }

      it "is unsupported" do
        expect(control.options.kind).to eq(:unsupported)
      end
    end

    context "with a model the registry says takes one" do
      let(:model_id) { "gpt-4.1" }

      it "is a range" do
        expect(control.options.kind).to eq(:range)
      end
    end
  end

  describe "#apply" do
    context "with a model that takes a temperature" do
      let(:model_id) { "gpt-4.1" }

      it "sends the temperature" do
        control.apply(chat, 0.4)

        expect(chat).to have_received(:with_temperature).with(0.4)
      end

      it "sends nothing without one" do
        control.apply(chat, nil)

        expect(chat).not_to have_received(:with_temperature)
      end

      it "sends the nearest bound for a value outside the range of the provider" do
        control.apply(chat, 3.5)

        expect(chat).to have_received(:with_temperature).with(2.0)
      end
    end

    context "with a model that thinks" do
      let(:model_id) { "gpt-5.1" }

      it "sends the temperature without thinking" do
        control.apply(chat, 0.4)

        expect(chat).to have_received(:with_temperature).with(0.4)
      end

      it "sends no temperature with thinking, as OpenAI refuses the pair" do
        control.apply(chat, 0.4, thinking: true)

        expect(chat).not_to have_received(:with_temperature)
      end
    end

    context "with a model that thinks on a provider that takes a temperature with thinking" do
      let(:connection) { create(:inference_provider, api_format: "gemini") }
      let(:model_id) { "gemini-2.5-flash" }

      it "sends the temperature with thinking" do
        control.apply(chat, 0.4, thinking: true)

        expect(chat).to have_received(:with_temperature).with(0.4)
        expect(control.muted_by_thinking?(true)).to be(false)
      end
    end

    context "with a model the registry does not know" do
      let(:model_id) { "my-finetune-v3" }

      it "sends the value without an upper bound" do
        control.apply(chat, 3.5)

        expect(chat).to have_received(:with_temperature).with(3.5)
      end

      it "sends the temperature while the model thinks" do
        control.apply(chat, 0.4, thinking: true)

        expect(chat).to have_received(:with_temperature).with(0.4)
      end
    end

    context "with a model that takes none" do
      let(:model_id) { "gpt-5" }

      it "sends nothing" do
        control.apply(chat, 0.4)

        expect(chat).not_to have_received(:with_temperature)
      end
    end
  end
end
