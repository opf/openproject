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

RSpec.describe AI::TextActions::SaveInstructionService, with_flag: { ai_text_actions: true } do
  shared_let(:user) { create(:user) }

  let(:instruction) { "Turn this into a friendly comment to the reporter and list what is missing." }
  let(:run) { create(:ai_text_transform_run, :instructed, :succeeded, user:, instruction:) }
  let(:gateway) { AI::TextTransforms::FakeGateway.new(answer: "Friendly bug reply") }

  subject(:call) { described_class.new(user:, run:, gateway:).call }

  it "saves the instruction as an active personal action named by the LLM" do
    expect(call).to be_success
    expect(call.result).to have_attributes(user:, label: "Friendly bug reply", prompt: instruction, active: true,
                                           usage_scope: "everywhere", personal?: true)
    expect(run.reload.saved_action).to eq(call.result)
  end

  it "asks for the name with the instruction only" do
    call

    expect(gateway.answer_calls).to eq([{ system: described_class::NAMING_PROMPT, user: instruction,
                                          timeout: described_class::NAMING_TIMEOUT }])
  end

  it "adds the action at the end of the user's personal actions" do
    create(:ai_text_action, user:)
    create(:ai_text_action)

    expect(call.result.position).to eq(2)
  end

  it "does not save the instruction twice" do
    first = call.result

    second = described_class.new(user:, run: run.reload, gateway:).call

    expect(second.result).to eq(first)
    expect(AI::TextAction.personal_for(user).count).to eq(1)
  end

  {
    "quotes and a full stop" => ["“Friendly bug reply”.", "Friendly bug reply"],
    "surrounding white space" => ["  Friendly\n bug reply  ", "Friendly bug reply"],
    "a long answer" => ["word " * 30, ("word " * 12).strip]
  }.each do |description, (answer, label)|
    it "cleans an answer with #{description}" do
      gateway = AI::TextTransforms::FakeGateway.new(answer:)

      expect(described_class.new(user:, run:, gateway:).call.result.label).to eq(label)
    end
  end

  {
    "fails" => AI::TextTransforms::FakeGateway.new(answer_error: AI::TextTransforms::Errors::TimedOut.new("slow")),
    "answers with nothing" => AI::TextTransforms::FakeGateway.new(answer: " \n "),
    "raises something unexpected" => AI::TextTransforms::FakeGateway.new(answer_error: RuntimeError.new("boom"))
  }.each do |description, failing_gateway|
    it "names the action after the start of the instruction when the LLM #{description}" do
      result = described_class.new(user:, run:, gateway: failing_gateway).call

      expect(result).to be_success
      expect(result.result.label).to eq("Turn this into a friendly comment to…")
    end
  end
end
