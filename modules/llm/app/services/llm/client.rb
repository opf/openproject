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

module Llm
  # A thin model-discovery client for an OpenAI-API-compatible server.
  #
  # Inference goes through Llm::Session and RubyLLM. Discovery deliberately
  # stays here, for two reasons. RubyLLM's model parsing discards max_model_len
  # and root, which are the only trustworthy statement of a self-hosted
  # deployment's real context window, and it substitutes OpenAI's capability
  # heuristics for arbitrary model ids.
  #
  # The configured base URL is expected to already contain the API version segment
  # (for example +https://example.com/v1+), matching what every provider documents
  # and what every OpenAI client library expects. This client only appends the
  # endpoint path.
  #
  # Errors come from Llm::Errors, which is shared with the RubyLLM-backed
  # inference path. They are aliased here because every existing caller rescues
  # them by their Llm::Client:: name, and both names refer to the same classes.
  class Client
    Error = Llm::Errors::Error
    ConnectionError = Llm::Errors::ConnectionError
    SsrfError = Llm::Errors::SsrfError
    TimeoutError = Llm::Errors::TimeoutError
    SslError = Llm::Errors::SslError
    AuthenticationError = Llm::Errors::AuthenticationError
    ApiError = Llm::Errors::ApiError
    ParseError = Llm::Errors::ParseError

    # The global httpx defaults (connect 3s / read 3s / request 10s, all
    # writable: false) are tuned for storage and webhook calls and are far too
    # tight for an inference endpoint. Every call site must override them.
    # Named for what it is: httpx options spread into .with. Llm::Session has a
    # PROBE_TIMEOUT of its own that is a plain number of seconds for Faraday, and
    # passing one where the other is expected fails far from the cause.
    PROBE_TIMEOUT_OPTIONS = {
      timeout: { connect_timeout: 5, read_timeout: 15, request_timeout: 20 }
    }.freeze

    def initialize(base_url:, api_key: nil, timeout: PROBE_TIMEOUT_OPTIONS, headers: {})
      @base_url = base_url.to_s.chomp("/")
      @api_key = api_key
      @timeout = timeout
      @headers = (headers || {}).compact_blank
    end

    # The model catalogue as the server reports it, verbatim.
    #
    # Kept verbatim on purpose: vLLM adds +max_model_len+ and +root+ to each card,
    # which is the only trustworthy source for a deployment's real context window.
    #
    # @param query [Hash] filter parameters, for a server that serves parts of its
    #   catalogue only on request
    # @return [Hash] the parsed +GET /models+ body
    def models(query = {})
      envelope(get("/models", query))
    end

    private

    attr_reader :base_url, :api_key, :timeout, :headers

    # A gateway may answer with the bare array rather than the list object the
    # OpenAI schema documents.
    def envelope(body)
      return body if body.is_a?(Hash) && body["data"].is_a?(Array)
      return body.merge("data" => []) if empty_list?(body)
      return { "object" => "list", "data" => body } if body.is_a?(Array)

      raise ParseError, "Response does not contain a model list"
    end

    # Ollama sends "data": null until its first model is pulled.
    def empty_list?(body)
      body.is_a?(Hash) && body["object"] == "list" && body.key?("data") && body["data"].nil?
    end

    def get(path, query = {})
      response = session.get(uri_for(path, query))
      # A connection-level failure yields an HTTPX::ErrorResponse. A real response
      # carrying a 4xx/5xx is an ordinary HTTPX::Response whose #error is also
      # populated (it delegates to #raise_for_status), so the response class, not
      # #error, is what distinguishes the two.
      raise_transport_error(response.error) if response.is_a?(HTTPX::ErrorResponse)
      handle_status(response)
      parse(response)
    rescue OpenProject::ServerSideRequestForgeryError
      # The SSRF plugin either raises directly or surfaces the error as
      # response.error, which #raise_transport_error covers.
      raise SsrfError, "Host resolves to a blocked address"
    rescue SystemCallError, SocketError, IOError => e
      # httpx only turns a socket error into an ErrorResponse while it connects.
      # macOS 27 reports a refused connection on the first read instead
      # (https://bugs.ruby-lang.org/issues/22223), and that one is raised.
      raise_transport_error(e)
    end

    # The key goes on first as a plain header so the connection's own headers can
    # override it. httpx's auth plugin appends rather than replaces, so calling
    # bearer_auth after .with(headers:) sent both values on one line and a
    # gateway expecting only its own token also received the stored key.
    def session
      request = OpenProject.httpx.with(timeout)
      request = request.with(headers: { "authorization" => "Bearer #{api_key}" }) if api_key.present?
      headers.any? ? request.with(headers:) : request
    end

    def uri_for(path, query = {})
      uri = URI.parse("#{base_url}#{path}")
      uri.query = query.to_query if query.present?
      uri
    rescue URI::InvalidURIError
      raise Llm::Errors::InvalidUrlError, "Invalid URL"
    end

    def raise_transport_error(error)
      case error
      when OpenProject::ServerSideRequestForgeryError
        raise SsrfError, "Host resolves to a blocked address"
      when HTTPX::TimeoutError, Errno::ETIMEDOUT
        raise TimeoutError, "Request timed out"
      when OpenSSL::SSL::SSLError
        raise SslError, error.class.name
      else
        raise ConnectionError, error.class.name
      end
    end

    def handle_status(response)
      status = response.status
      return if status.in?(200..299)

      raise AuthenticationError, "Server rejected the API key (#{status})" if status.in?([401, 403])

      raise ApiError.new("Server responded with #{status}", status:)
    end

    # Parses the body directly rather than through HTTPX's +#json+, which insists on a
    # JSON content type. Self-hosted servers behind a proxy do not reliably set one,
    # and a content-type mismatch is not a reason to call a working server broken.
    def parse(response)
      JSON.parse(response.body.to_s)
    rescue JSON::ParserError
      raise ParseError, "Response is not valid JSON"
    end
  end
end
