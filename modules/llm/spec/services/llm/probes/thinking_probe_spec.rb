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

RSpec.describe Llm::Probes::ThinkingProbe, :webmock do
  subject(:result) { described_class.new(connection).call("some-model", "low") }

  let(:connection) { build(:inference_provider, base_url: "https://example.com/v1") }
  let(:completions) { "https://example.com/v1/chat/completions" }

  def stub_completion(status:, body:)
    stub_request(:post, completions)
      .to_return(status:, headers: { "Content-Type" => "application/json" }, body: body.to_json)
  end

  context "when the server answers the request" do
    before { stub_completion(status: 200, body: { choices: [{ message: { role: "assistant", content: "OK" } }] }) }

    it "accepts the value and sends it with a small output limit" do
      expect(result).to be_accepted
      expect(WebMock).to(have_requested(:post, completions).with do |request|
        body = JSON.parse(request.body)
        body["reasoning_effort"] == "low" && body["max_completion_tokens"].to_i <= described_class::MAX_OUTPUT_TOKENS
      end)
    end
  end

  context "when the server refuses the thinking value with 400" do
    before { stub_completion(status: 400, body: { error: { message: "Unsupported value: 'reasoning_effort'" } }) }

    it { expect(result).to be_rejected }
  end

  context "when the server refuses the request with 400 for another reason" do
    before { stub_completion(status: 400, body: { error: { message: "Invalid value for 'messages'." } }) }

    it "says nothing about the value" do
      expect(result.state).to eq(:inconclusive)
    end
  end

  context "when the server throttles the request" do
    before { stub_completion(status: 429, body: { error: { message: "Slow down" } }) }

    it { expect(result.state).to eq(:inconclusive) }
  end

  context "when the server does not answer in time" do
    before { stub_request(:post, completions).to_timeout }

    it { expect(result.state).to eq(:inconclusive) }
  end

  context "when the credentials are refused" do
    before { stub_completion(status: 401, body: { error: { message: "Bad key" } }) }

    it "is inconclusive and names the reason" do
      expect(result.state).to eq(:inconclusive)
      expect(result.reason).to eq("unauthorized")
    end
  end
end
