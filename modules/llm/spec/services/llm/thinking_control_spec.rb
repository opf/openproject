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

RSpec.describe Llm::ThinkingControl do
  subject(:control) { described_class.new(connection:, model_id:) }

  let(:connection) { create(:inference_provider) }
  let(:chat) { instance_double(RubyLLM::Chat) }

  describe "#options" do
    context "with a model the registry does not know" do
      let(:model_id) { "my-finetune-v3" }

      it "asks for free text" do
        expect(control.options.kind).to eq(:free_text)
        expect(control.options.choices).to be_empty
      end
    end

    context "with a model whose registry entry lists effort values" do
      let(:model_id) { "gpt-5.1" }

      it "offers off as none and the effort values the model allows" do
        expect(control.options.kind).to eq(:select)
        expect(control.options.choices).to eq(["none", "low", "medium", "high"])
      end
    end

    context "with a model whose registry entry cannot turn thinking off" do
      let(:model_id) { "gpt-5" }

      it "offers the model default as a blank value instead of off" do
        expect(control.options.kind).to eq(:select)
        expect(control.options.choices.first).to eq("")
        expect(control.options.choices).not_to include("none")
      end
    end

    context "with a known model that cannot think" do
      let(:model_id) { "gpt-4.1" }

      it "is unsupported" do
        expect(control.options.kind).to eq(:unsupported)
      end
    end

    context "with an unknown model an administrator marked as not reasoning" do
      let(:model_id) { "my-finetune-v3" }

      before do
        create(:llm_capability_verdict, inference_provider: connection, model_id:, capability: "reasoning", state: "unsupported",
                                        source: "admin")
      end

      it "is unsupported" do
        expect(control.options.kind).to eq(:unsupported)
      end
    end
  end

  describe "#accepts?" do
    context "with a model the registry knows" do
      let(:model_id) { "gpt-5.1" }

      ["", "none", "low", "high"].each do |value|
        it "accepts #{value.inspect}" do
          expect(control.accepts?(value)).to be(true)
        end
      end

      it "rejects any other value" do
        expect(control.accepts?("bogus")).to be(false)
      end
    end

    context "with a known model that cannot think" do
      let(:model_id) { "gpt-4.1" }

      it "accepts only off" do
        expect(control.accepts?("")).to be(true)
        expect(control.accepts?("low")).to be(false)
      end
    end
  end

  describe "#enabled?" do
    context "with a model the registry does not know" do
      let(:model_id) { "my-finetune-v3" }

      it "is on for any value but a blank one or none" do
        expect(control.enabled?("low")).to be(true)
        expect(control.enabled?("")).to be(false)
        expect(control.enabled?("none")).to be(false)
      end
    end

    context "with a model the registry knows" do
      let(:model_id) { "gpt-5.1" }

      it "is on for a level the model offers only" do
        expect(control.enabled?("high")).to be(true)
        expect(control.enabled?("bogus")).to be(false)
        expect(control.enabled?("")).to be(false)
        expect(control.enabled?("none")).to be(false)
      end
    end
  end

  describe "#apply" do
    before do
      allow(chat).to receive(:with_thinking).and_return(chat)
    end

    context "with a model the registry does not know" do
      let(:model_id) { "my-finetune-v3" }

      it "sends nothing for a blank value" do
        expect(control.apply(chat, "")).to eq(chat)
        expect(chat).not_to have_received(:with_thinking)
      end

      it "sends any other value as the effort" do
        control.apply(chat, "low")

        expect(chat).to have_received(:with_thinking).with(effort: "low")
      end

      context "when an administrator marked the model as not reasoning" do
        before do
          create(:llm_capability_verdict, inference_provider: connection, model_id:, capability: "reasoning",
                                          state: "unsupported", source: "admin")
        end

        it "sends nothing" do
          control.apply(chat, "low")

          expect(chat).not_to have_received(:with_thinking)
        end
      end
    end

    context "with a model the registry can turn thinking off for" do
      let(:model_id) { "gpt-5.1" }

      it "turns thinking off for a blank value" do
        control.apply(chat, "")

        expect(chat).to have_received(:with_thinking).with(false)
      end

      it "turns thinking off for none" do
        control.apply(chat, "none")

        expect(chat).to have_received(:with_thinking).with(false)
      end

      it "turns thinking off for a value the model does not offer" do
        control.apply(chat, "on")

        expect(chat).to have_received(:with_thinking).with(false)
      end

      it "sends the chosen level as the effort" do
        control.apply(chat, "high")

        expect(chat).to have_received(:with_thinking).with(effort: "high")
      end
    end

    context "with a model the registry cannot turn thinking off for" do
      let(:model_id) { "gpt-5" }

      ["", "none"].each do |value|
        it "sends nothing for #{value.inspect}" do
          expect(control.apply(chat, value)).to eq(chat)
          expect(chat).not_to have_received(:with_thinking)
        end
      end
    end

    context "with a model that takes a token budget" do
      let(:connection) { create(:inference_provider, api_format: "anthropic") }
      let(:model_id) { "claude-sonnet-4-5" }

      it "turns thinking off for a blank value" do
        control.apply(chat, "")

        expect(chat).to have_received(:with_thinking).with(false)
      end

      it "turns thinking on with its default for the on value" do
        control.apply(chat, "on")

        expect(chat).to have_received(:with_thinking).with(true)
      end
    end

    context "with a model that cannot think" do
      let(:model_id) { "gpt-4.1" }

      it "sends nothing" do
        control.apply(chat, "low")

        expect(chat).not_to have_received(:with_thinking)
      end
    end
  end
end
