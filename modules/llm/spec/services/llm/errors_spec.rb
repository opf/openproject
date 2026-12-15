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

RSpec.describe Llm::Errors do
  def rubyllm_response(status)
    instance_double(Faraday::Env, status:)
  end

  describe ".translate" do
    it "maps an unauthorized response onto an authentication error" do
      translated = described_class.translate(RubyLLM::UnauthorizedError.new("nope", response: rubyllm_response(401)))

      expect(translated).to be_a(Llm::Errors::AuthenticationError)
    end

    it "maps a forbidden response onto an authentication error" do
      translated = described_class.translate(RubyLLM::ForbiddenError.new("nope", response: rubyllm_response(403)))

      expect(translated).to be_a(Llm::Errors::AuthenticationError)
    end

    it "maps an exceeded context window onto a context length error" do
      translated = described_class.translate(
        RubyLLM::ContextLengthExceededError.new("too long", response: rubyllm_response(400))
      )

      expect(translated).to be_a(Llm::Errors::ContextLengthError)
      expect(translated.status).to eq(400)
    end

    it "maps throttling onto a rate limited error" do
      translated = described_class.translate(RubyLLM::RateLimitError.new("slow down", response: rubyllm_response(429)))

      expect(translated).to be_a(Llm::Errors::RateLimitedError)
    end

    it "maps a bad request onto an invalid input error carrying the status" do
      translated = described_class.translate(RubyLLM::BadRequestError.new("bad", response: rubyllm_response(400)))

      expect(translated).to be_a(Llm::Errors::InvalidInputError)
      expect(translated.status).to eq(400)
    end

    [413, 422].each do |status|
      it "maps a #{status} onto an invalid input error carrying the status" do
        translated = described_class.translate(RubyLLM::Error.new("refused", response: rubyllm_response(status)))

        expect(translated).to be_a(Llm::Errors::InvalidInputError)
        expect(translated.status).to eq(status)
      end
    end

    # A server that does not implement the endpoint answers 404/405/501, which
    # RubyLLM's middleware raises as a bare Error. This is the path that tells a
    # probe "this model cannot do that" rather than "the server is broken".
    it "maps an unimplemented endpoint onto an api error carrying the status" do
      translated = described_class.translate(RubyLLM::Error.new("not found", response: rubyllm_response(404)))

      expect(translated).to be_an_instance_of(Llm::Errors::ApiError)
      expect(translated.status).to eq(404)
    end

    it "maps a misconfiguration onto a configuration error" do
      expect(described_class.translate(RubyLLM::ConfigurationError.new("missing key")))
        .to be_a(Llm::Errors::ConfigurationError)
      expect(described_class.translate(RubyLLM::ModelNotFoundError.new("no such model")))
        .to be_a(Llm::Errors::ConfigurationError)
    end

    it "maps transport failures onto connection errors" do
      expect(described_class.translate(Faraday::TimeoutError.new("timeout")))
        .to be_a(Llm::Errors::TimeoutError)
      expect(described_class.translate(Faraday::ConnectionFailed.new("refused")))
        .to be_a(Llm::Errors::ConnectionError)
      expect(described_class.translate(JSON::ParserError.new("unexpected token")))
        .to be_a(Llm::Errors::ParseError)
    end

    it "maps a failed TLS handshake onto its own connection error" do
      expect(described_class.translate(Faraday::SSLError.new("certificate verify failed")))
        .to be_a(Llm::Errors::SslError)
      expect(described_class.translate(OpenSSL::SSL::SSLError.new("certificate verify failed")))
        .to be_a(Llm::Errors::SslError)
    end

    it "maps an address blocked by the SSRF filter onto an SSRF error" do
      expect(described_class.translate(OpenProject::ServerSideRequestForgeryError.new("blocked")))
        .to be_a(Llm::Errors::SsrfError)
      expect(described_class.translate(HTTPX::ServerSideRequestForgeryError.new("scheme not allowed")))
        .to be_a(Llm::Errors::SsrfError)
    end

    it "keeps a TLS failure rescuable as a connection error" do
      expect(described_class.translate(Faraday::SSLError.new("certificate verify failed")))
        .to be_a(Llm::Errors::ConnectionError)
    end

    it "passes an already translated error through untouched" do
      original = Llm::Errors::SsrfError.new("Host resolves to a blocked address")

      expect(described_class.translate(original)).to be(original)
    end

    it "maps a server error that HTTP/2 re-raised as a protocol error by its cause" do
      wrapped = begin
        begin
          raise RubyLLM::BadRequestError.new("Reasoning is mandatory", response: rubyllm_response(400))
        rescue RubyLLM::BadRequestError => e
          raise HTTP2::Error::ProtocolError, e.message
        end
      rescue HTTP2::Error::ProtocolError => e
        e
      end

      translated = described_class.translate(wrapped)

      expect(translated).to be_a(Llm::Errors::ApiError)
      expect(translated.status).to eq(400)
    end

    it "keeps a protocol error without a server response a transport error" do
      translated = described_class.translate(HTTP2::Error::ProtocolError.new("payload too large"))

      expect(translated).not_to be_a(Llm::Errors::ApiError)
    end

    # An OpenAI-compatible gateway echoes the submitted Authorization header,
    # upstream provider URLs and internal hostnames in its error payloads, and
    # RubyLLM puts that payload straight into the exception message.
    it "never carries the upstream message into the translated error" do
      secret = "Bearer sk-super-secret upstream=http://10.0.0.5:8000"

      http_errors = [RubyLLM::Error, RubyLLM::BadRequestError, RubyLLM::ForbiddenError,
                     RubyLLM::ContextLengthExceededError, RubyLLM::OverloadedError,
                     RubyLLM::PaymentRequiredError, RubyLLM::RateLimitError, RubyLLM::ServerError,
                     RubyLLM::ServiceUnavailableError, RubyLLM::UnauthorizedError]
      plain_errors = [RubyLLM::ConfigurationError, RubyLLM::ModelNotFoundError]

      errors = http_errors.map { |klass| klass.new(secret, response: rubyllm_response(400)) } +
               plain_errors.map { |klass| klass.new(secret) }

      errors.each do |error|
        message = described_class.translate(error).message

        expect(message).not_to include("sk-super-secret")
        expect(message).not_to include("10.0.0.5")
      end
    end
  end

  describe ".wrap" do
    it "returns the block's value when nothing is raised" do
      expect(described_class.wrap { :fine }).to be(:fine)
    end

    it "re-raises a RubyLLM failure as an Llm::Errors" do
      expect { described_class.wrap { raise RubyLLM::UnauthorizedError.new("nope", response: rubyllm_response(401)) } }
        .to raise_error(Llm::Errors::AuthenticationError)
    end
  end

  describe ".transient?" do
    def self.api_error(status) = Llm::Errors::ApiError.new("Server responded with #{status || 'an error'}", status:)

    {
      "a refused connection" => Llm::Errors::ConnectionError.new("Errno::ECONNREFUSED"),
      "a timeout" => Llm::Errors::TimeoutError.new("Request timed out"),
      "a failed TLS handshake" => Llm::Errors::SslError.new("OpenSSL::SSL::SSLError"),
      "a response without a status" => api_error(nil),
      "a request timeout" => api_error(408),
      "throttling" => Llm::Errors::RateLimitedError.new("Server is rate limiting requests", status: 429),
      "a server error" => api_error(500),
      "a bad gateway" => api_error(502),
      "an unavailable server" => api_error(503),
      "a gateway timeout" => api_error(504)
    }.each do |failure, error|
      it "holds for #{failure}" do
        expect(described_class.transient?(error)).to be(true)
      end
    end

    {
      "a host blocked by the SSRF policy" => Llm::Errors::SsrfError.new("Host resolves to a blocked address"),
      "a URL that does not parse" => Llm::Errors::InvalidUrlError.new("Invalid URL"),
      "rejected credentials" => Llm::Errors::AuthenticationError.new("Server rejected the API key (401)"),
      "an unreadable answer" => Llm::Errors::ParseError.new("Response is not valid JSON"),
      "an unusable configuration" => Llm::Errors::ConfigurationError.new("The connection is not usable as configured"),
      "an api_format no adapter serves" => Llm::Adapters::UnsupportedFormat.new("unknown"),
      "a bad request" => Llm::Errors::InvalidInputError.new("Server responded with 400", status: 400),
      "an exceeded context window reported as throttling" =>
        Llm::Errors::ContextLengthError.new("Prompt exceeds the model's context window", status: 429),
      "a missing endpoint" => api_error(404),
      "a refused method" => api_error(405),
      "an unimplemented endpoint" => api_error(501),
      "an error outside the taxonomy" => RuntimeError.new("unexpected")
    }.each do |failure, error|
      it "does not hold for #{failure}" do
        expect(described_class.transient?(error)).to be(false)
      end
    end
  end

  describe "the Llm::Client aliases" do
    it "resolve to the same classes, so existing rescues keep working" do
      expect(Llm::Client::Error).to be(Llm::Errors::Error)
      expect(Llm::Client::ApiError).to be(Llm::Errors::ApiError)
      expect(Llm::Client::SsrfError).to be(Llm::Errors::SsrfError)
    end
  end
end
