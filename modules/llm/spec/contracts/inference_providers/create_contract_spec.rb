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
require "contracts/shared/model_contract_shared_context"

RSpec.describe InferenceProviders::CreateContract, :check_errors_i18n, :llm_server_helpers, :webmock do
  include_context "ModelContract shared context"

  let(:current_user) { build_stubbed(:admin) }
  let(:base_url) { "https://example.com/v1" }
  let(:provider) { build(:inference_provider, base_url:) }
  let(:contract) { described_class.new(provider, current_user) }

  let!(:models_request) { mock_llm_models_response(base_url) }

  it_behaves_like "contract is valid for active admins and invalid for regular users"

  context "when the server answers with a model list" do
    include_examples "contract is valid"

    it "probes the server exactly once" do
      contract.validate

      expect(models_request).to have_been_made.once
    end
  end

  context "when the server rejects the credentials" do
    let!(:models_request) { mock_llm_models_response(base_url, response_code: 401) }

    it "logs the failure without the URL it probed" do
      logged = []
      allow(Rails.logger).to receive(:info) { |*args, &block| logged << (block ? block.call : args.first) }

      contract.validate

      expect(logged.join).to include("a new provider")
      expect(logged.join).not_to include("example.com")
    end

    include_examples "contract is invalid", api_key: :invalid_api_key
  end

  context "when the server does not answer in time" do
    let!(:models_request) { mock_llm_models_response(base_url, timeout: true) }

    include_examples "contract is invalid", base_url: :request_timed_out
  end

  context "when the TLS handshake fails" do
    let!(:models_request) { mock_llm_models_response(base_url, raise_error: OpenSSL::SSL::SSLError) }

    include_examples "contract is invalid", base_url: :ssl_error
  end

  [405, 501].each do |status|
    context "when the server answers #{status} for the model list" do
      let!(:models_request) { mock_llm_models_response(base_url, response_code: status) }

      include_examples "contract is valid"
    end
  end

  context "when the server answers 404 for the model list" do
    let!(:models_request) { mock_llm_models_response(base_url, response_code: 404) }

    include_examples "contract is invalid", base_url: :models_endpoint_missing
  end

  context "with a format that does not discover models from the server" do
    let(:provider) { build(:inference_provider, api_format: "anthropic", base_url:) }

    it "does not contact the base URL" do
      contract.validate

      expect(models_request).not_to have_been_made
    end
  end

  context "with another format that discovers models from the server" do
    let(:base_url) { "https://openrouter.ai/api/v1" }
    let(:provider) { build(:inference_provider, api_format: "openrouter", base_url:) }

    include_examples "contract is valid"

    it "probes the server exactly once" do
      contract.validate

      expect(models_request).to have_been_made.once
    end
  end

  context "when the endpoint is not OpenAI-compatible" do
    let!(:models_request) { mock_llm_models_response(base_url, body: "<html>login</html>") }

    include_examples "contract is invalid", base_url: :not_openai_compatible
  end

  context "when the server refuses the connection" do
    let!(:models_request) { mock_llm_models_response(base_url, raise_error: Errno::ECONNREFUSED) }

    include_examples "contract is invalid", base_url: :cannot_be_connected_to
  end

  context "when the host is blocked by the SSRF policy" do
    let!(:models_request) { mock_llm_models_response(base_url, raise_error: OpenProject::ServerSideRequestForgeryError) }

    include_examples "contract is invalid", base_url: :ssrf_filtered
  end

  context "when the base URL is blank" do
    let(:base_url) { "" }

    include_examples "contract is invalid", base_url: :blank

    it "does not contact the server" do
      contract.validate

      expect(models_request).not_to have_been_made
    end
  end

  context "with an unknown API format" do
    let(:provider) { build(:inference_provider, api_format: "carrier_pigeon", base_url:) }

    include_examples "contract is invalid", api_format: :inclusion
  end

  context "with a format whose credentials cannot be stored" do
    let(:provider) { build(:inference_provider, api_format: "bedrock", base_url:) }

    include_examples "contract is invalid", api_format: :exclusion
  end

  context "when the base URL is not a URL at all" do
    let(:base_url) { "not a url" }

    include_examples "contract is invalid", base_url: :invalid_url

    it "does not contact the server" do
      contract.validate

      expect(models_request).not_to have_been_made
    end
  end

  context "with custom headers, which no form offers" do
    before { provider.custom_headers = { "api-version" => "2024-02-01" } }

    include_examples "contract is invalid", custom_headers: :error_readonly
  end
end
