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
require_module_spec_helper

RSpec.describe Llm::TextTransformGateway, :llm_server_helpers, :webmock,
               with_flag: { llm_connection: true },
               with_settings: { llm_features_enabled: true } do
  subject(:gateway) { described_class.new }

  let(:base_url) { "https://example.com/v1" }
  let(:completions) { "#{base_url}/chat/completions" }

  def stream_response(*chunks)
    events = chunks.map do |content|
      { id: "chatcmpl-1", object: "chat.completion.chunk", model: "qwen3.6-27b",
        choices: [{ index: 0, delta: { content: }, finish_reason: nil }] }
    end
    body = "#{events.map { |event| "data: #{event.to_json}\n\n" }.join}data: [DONE]\n\n"
    { status: 200, headers: { "Content-Type" => "text/event-stream" }, body: }
  end

  def stub_stream(*chunks)
    stub_request(:post, completions).to_return(stream_response(*chunks))
  end

  def bad_request(message)
    { status: 400, body: { error: { message:, type: "invalid_request_error" } }.to_json }
  end

  def stream(&)
    gateway.stream(system: "Fix the grammar.", user: "Teh text", timeout: 30, &)
  end

  describe "#readiness" do
    it "is not ready while the description assistant cannot resolve a model" do
      expect(gateway.readiness).not_to be_ready
      expect(gateway.readiness.reason).to eq(:no_connection)
    end

    it "is ready once the description assistant resolves to a model" do
      create(:llm_connection, :with_models, default_chat_model_identifier: "qwen3.6-27b")

      expect(gateway.readiness).to be_ready
    end

    %i[unbound incapable].each do |status|
      it "is not ready and reports #{status} when the resolution is #{status}" do
        resolution = instance_double(Llm::Runtime::Resolution, ready?: false, status:)
        allow(Llm::Runtime).to receive(:for).with(:description_assistant).and_return(resolution)

        expect(gateway.readiness).not_to be_ready
        expect(gateway.readiness.reason).to eq(status)
      end
    end
  end

  describe "#stream" do
    let!(:connection) { create(:llm_connection, :with_models, default_chat_model_identifier: "qwen3.6-27b") }

    it "gives the session the run's budget as timeout and forbids retries" do
      stub_stream("ok")
      allow(Llm::Session).to receive(:for).and_call_original

      stream { nil }

      expect(Llm::Session).to have_received(:for).with(connection, timeout: 30, max_retries: 0)
    end

    it "resolves the model once for the readiness check and the completion" do
      stub_stream("ok")
      allow(Llm::Runtime).to receive(:for).and_call_original

      gateway.readiness
      stream { nil }

      expect(Llm::Runtime).to have_received(:for).once
    end

    it "streams the completion for the resolved model and returns the full text" do
      stub_stream("Hello", " world")
      deltas = []

      text = stream { |delta| deltas << delta }

      expect(deltas).to eq(["Hello", " world"])
      expect(text).to eq("Hello world")
    end

    it "yields chunks without content as empty deltas" do
      stub_stream(nil, "Hello", nil, " world")
      deltas = []

      text = stream { |delta| deltas << delta }

      expect(deltas).to eq(["", "Hello", "", " world"])
      expect(text).to eq("Hello world")
    end

    it "reports an upstream error when the model answers without any text" do
      stub_stream(nil, "")

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::Upstream)
    end

    it "sends the instructions ahead of the content as a streamed chat completion" do
      stub_stream("ok")

      stream { nil }

      expect(WebMock).to(have_requested(:post, completions).with do |request|
        body = JSON.parse(request.body)
        body["model"] == "qwen3.6-27b" &&
          body["stream"] == true &&
          body["messages"] == [{ "role" => "system", "content" => "Fix the grammar." },
                               { "role" => "user", "content" => "Teh text" }]
      end)
    end

    it "asks the model not to reason before answering" do
      stub_stream("ok")

      stream { nil }

      expect(WebMock).to(have_requested(:post, completions).with do |request|
        JSON.parse(request.body)["reasoning_effort"] == "none"
      end)
    end

    ["Unsupported parameter: 'reasoning_effort' is not supported with this model.",
     "Argument not supported on this model: reasoningEffort",
     "Reasoning is mandatory for this endpoint and cannot be disabled."].each do |message|
      it "retries once without the reasoning setting when the server answers #{message.inspect}" do
        stub_request(:post, completions)
          .to_return(bad_request(message))
          .then.to_return(stream_response("Hello"))

        expect(stream { nil }).to eq("Hello")

        expect(WebMock).to have_requested(:post, completions).twice
        expect(WebMock).to(have_requested(:post, completions).once.with do |request|
          !JSON.parse(request.body).key?("reasoning_effort")
        end)
      end
    end

    it "reports an upstream error when the retry is rejected as well" do
      stub_request(:post, completions).to_return(bad_request("Unsupported parameter: 'reasoning_effort'"))

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::Upstream)
      expect(WebMock).to have_requested(:post, completions).twice
    end

    it "does not retry a bad request unrelated to reasoning" do
      stub_request(:post, completions).to_return(bad_request("Invalid value for 'temperature'."))

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::Upstream)
      expect(WebMock).to have_requested(:post, completions).once
    end

    it "does not retry once text has been streamed" do
      stub_request(:post, completions)
        .to_return(bad_request("Unsupported parameter: 'reasoning_effort'"))
        .then.to_return(stream_response("Hello"))
      allow(RubyLLM::Chat).to receive(:new).and_wrap_original do |new, *args, **kwargs|
        new.call(*args, **kwargs).tap do |chat|
          allow(chat).to receive(:ask).and_wrap_original do |ask, user, &block|
            block.call(RubyLLM::Chunk.new(role: :assistant, content: "Hel"))
            ask.call(user, &block)
          end
        end
      end
      deltas = []

      expect { stream { |delta| deltas << delta } }.to raise_error(AI::TextTransforms::Errors::Upstream)
      expect(deltas).to eq(["Hel"])
      expect(WebMock).to have_requested(:post, completions).once
    end

    it "lets a cancellation raised by the consumer through untranslated" do
      stub_stream("Hello", " world")

      expect { stream { raise AI::TextTransforms::Cancelled } }
        .to raise_error(AI::TextTransforms::Cancelled)
    end

    it "lets an exceeded budget raised by the consumer through untranslated" do
      stub_stream(nil, nil)

      expect { stream { raise AI::TextTransforms::Errors::TimedOut, "budget exceeded" } }
        .to raise_error(AI::TextTransforms::Errors::TimedOut, "budget exceeded")
    end

    it "lets an unexpected error raised by the consumer through untranslated" do
      stub_stream("Hello")

      expect { stream { raise ActiveRecord::InvalidForeignKey, "run gone" } }
        .to raise_error(ActiveRecord::InvalidForeignKey, "run gone")
    end

    it "reports a read timeout as a timed out transform" do
      stub_request(:post, completions).to_raise(Net::ReadTimeout)

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::TimedOut)
    end

    it "reports an unreachable server as a failed connection" do
      stub_request(:post, completions).to_raise(Errno::ECONNREFUSED)

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::ConnectionFailed)
    end

    it "reports a server error as an upstream error without leaking its body" do
      stub_request(:post, completions).to_return(status: 500, body: '{"error":"secret details"}')

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::Upstream) do |error|
        expect(error.message).not_to include("secret details")
      end
    end

    it "reports a throttling server as rate limited without retrying" do
      stub_request(:post, completions)
        .to_return(status: 429, body: '{"error":{"message":"slow down","type":"requests","code":"rate_limit_exceeded"}}')

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::RateLimited)
      expect(WebMock).to have_requested(:post, completions).once
    end

    it "reports a prompt beyond the model's context window as too long" do
      stub_request(:post, completions)
        .to_return(status: 400, body: '{"error":{"message":"This model\'s maximum context length is 8192 tokens."}}')

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::ContextTooLong)
      expect(WebMock).to have_requested(:post, completions).once
    end

    it "reports a rejected API key as an upstream error" do
      stub_request(:post, completions).to_return(status: 401, body: '{"error":{"message":"bad key"}}')

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::Upstream)
    end

    it "does not retry a failed completion" do
      stub_request(:post, completions).to_return(status: 503, body: "{}")

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::Upstream)
      expect(WebMock).to have_requested(:post, completions).once
    end

    it "reports the assistant as not available when no model resolves" do
      connection.update!(default_chat_model: nil)

      expect { stream { nil } }.to raise_error(AI::TextTransforms::Errors::NotAvailable)
    end
  end

  describe "#answer" do
    let!(:connection) { create(:llm_connection, :with_models, default_chat_model_identifier: "qwen3.6-27b") }

    def answer
      gateway.answer(system: "Name this instruction.", user: "Shorten this.", timeout: 5)
    end

    it "returns the whole completion with the given timeout" do
      stub_stream("Shorten", " text")
      allow(Llm::Session).to receive(:for).and_call_original

      expect(answer).to eq("Shorten text")
      expect(Llm::Session).to have_received(:for).with(connection, timeout: 5, max_retries: 0)
    end

    it "raises an upstream error for an empty completion" do
      stub_stream(" ")

      expect { answer }.to raise_error(AI::TextTransforms::Errors::Upstream)
    end

    it "translates errors of the LLM" do
      stub_request(:post, completions).to_return(status: 429, body: { error: { message: "Slow down" } }.to_json)

      expect { answer }.to raise_error(AI::TextTransforms::Errors::RateLimited)
    end
  end

  describe "registration with the text transform port" do
    it "is the gateway the port builds by default" do
      expect(AI::TextTransforms::Gateway.build).to be_a(described_class)
    end

    it "is built through the port's factory when asked on the subclass" do
      expect(described_class.build).to be_a(described_class)
    end
  end
end
