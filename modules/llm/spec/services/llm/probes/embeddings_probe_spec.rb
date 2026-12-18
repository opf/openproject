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

RSpec.describe Llm::Probes::EmbeddingsProbe, :webmock do
  subject(:result) { described_class.new(connection).call("some-model")[:embeddings] }

  let(:connection) { build(:inference_provider, base_url: "https://example.com/v1") }

  def stub_embeddings(status:, body:)
    stub_request(:post, "https://example.com/v1/embeddings")
      .to_return(status:, headers: { "Content-Type" => "application/json" }, body: body.to_json)
  end

  context "when the server returns a vector" do
    before { stub_embeddings(status: 200, body: { data: [{ embedding: [0.1, 0.2, 0.3] }] }) }

    it "is supported and captures the dimension count" do
      expect(result.state).to eq(:supported)
      expect(result.detail["dimensions"]).to eq(3)
    end
  end

  context "when the server returns an empty data array" do
    before { stub_embeddings(status: 200, body: { data: [] }) }

    it { expect(result.state).to eq(:unknown) }
  end

  context "when the server refuses the request with 400" do
    before { stub_embeddings(status: 400, body: { error: "nope" }) }

    it "is unsupported" do
      expect(result.state).to eq(:unsupported)
      expect(result.detail["http_status"]).to eq(400)
    end
  end

  # A gateway routing chat completions and nothing else answers these for every
  # model, so reading them as a refusal would mark them all incapable for good.
  [404, 405, 501].each do |status|
    context "when the server has no embeddings route and says so with #{status}" do
      before { stub_embeddings(status:, body: { error: "nope" }) }

      it "is unknown rather than a refusal by the model" do
        expect(result.state).to eq(:unknown)
        expect(result.detail["reason"]).to eq("http_#{status}")
      end
    end
  end

  {
    429 => "http_429",
    500 => "http_500",
    502 => "http_502",
    503 => "http_503",
    401 => "unauthorized",
    403 => "unauthorized"
  }.each do |status, reason|
    context "when the server answers #{status}" do
      before { stub_embeddings(status:, body: { error: "no" }) }

      it "is unknown, as a failure of the whole server" do
        expect(result.state).to eq(:unknown)
        expect(result.detail["reason"]).to eq(reason)
        expect(described_class).to be_server_wide(result.detail["reason"])
      end
    end
  end

  context "when the server does not answer in time" do
    before { stub_request(:post, "https://example.com/v1/embeddings").to_raise(Net::ReadTimeout) }

    it "is unknown, as a failure of the whole server" do
      expect(result.state).to eq(:unknown)
      expect(result.detail["reason"]).to eq("timeout_error")
      expect(described_class).to be_server_wide(result.detail["reason"])
    end
  end

  context "when the server refuses the connection" do
    before { stub_request(:post, "https://example.com/v1/embeddings").to_raise(Errno::ECONNREFUSED) }

    it "is unknown, as a failure of the whole server" do
      expect(result.state).to eq(:unknown)
      expect(result.detail["reason"]).to eq("connection_error")
      expect(described_class).to be_server_wide(result.detail["reason"])
    end
  end

  context "when the TLS handshake fails" do
    before { stub_request(:post, "https://example.com/v1/embeddings").to_raise(OpenSSL::SSL::SSLError) }

    it "is unknown, as a failure of the whole server" do
      expect(result.state).to eq(:unknown)
      expect(result.detail["reason"]).to eq("ssl_error")
      expect(described_class).to be_server_wide(result.detail["reason"])
    end
  end

  context "when the server refuses the model" do
    before { stub_embeddings(status: 400, body: { error: "nope" }) }

    it { expect(described_class).not_to be_server_wide(result.detail["reason"]) }
  end

  describe "custom dimensions" do
    subject(:results) { described_class.new(connection).call("some-model") }

    let(:embeddings_url) { "https://example.com/v1/embeddings" }

    def answer(status: 200)
      stub_request(:post, embeddings_url).to_return do |request|
        { status:, headers: { "Content-Type" => "application/json" },
          body: yield(JSON.parse(request.body)["dimensions"]).to_json }
      end
    end

    def vector_of(size) = { data: [{ embedding: Array.new(size, 0.1) }] }

    it "is supported when the model answers at the size asked for" do
      answer { |requested_dimensions| vector_of(requested_dimensions || 3) }

      expect(results[:custom_dimensions]).to have_attributes(state: :supported, detail: { "dimensions" => 2 })
    end

    it "is unsupported when the model answers at its own size regardless" do
      answer { vector_of(3) }

      expect(results[:custom_dimensions])
        .to have_attributes(state: :unsupported, detail: { "reason" => "ignored", "dimensions" => 3 })
    end

    it "is unsupported when the server refuses the size" do
      stub_request(:post, embeddings_url).to_return(status: 200, headers: { "Content-Type" => "application/json" },
                                                    body: vector_of(3).to_json)
      stub_request(:post, embeddings_url).with(body: hash_including("dimensions" => 2))
        .to_return(status: 400, headers: { "Content-Type" => "application/json" },
                   body: { error: { message: "only supports [1, 3] matryoshka dimensions" } }.to_json)

      expect(results[:custom_dimensions]).to have_attributes(state: :unsupported, detail: { "http_status" => 400 })
    end

    it "is unknown when the request fails for another reason" do
      answer { |requested_dimensions| requested_dimensions ? { data: [] } : vector_of(3) }

      expect(results[:custom_dimensions].state).to eq(:unknown)
    end

    it "is not asked of a model that does not embed" do
      answer(status: 400) { { error: "nope" } }

      expect(results).to eq(embeddings: results[:embeddings])
      expect(a_request(:post, embeddings_url)).to have_been_made.once
    end
  end
end
