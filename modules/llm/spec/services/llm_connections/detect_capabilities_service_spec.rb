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

RSpec.describe LlmConnections::DetectCapabilitiesService, :llm_server_helpers, :webmock do
  subject(:service) { described_class.new(provider) }

  let(:base_url) { "https://example.com/v1" }
  let(:provider) { create(:inference_provider, :with_models, base_url:, api_key: "sk-test") }

  def embeddings_verdicts = provider.capability_verdicts.for_capability(:embeddings)

  def embeddings_verdict(model_id) = embeddings_verdicts.find_by(model_id:)

  def custom_dimensions_verdict(model_id)
    provider.capability_verdicts.for_capability(:custom_dimensions).find_by(model_id:)
  end

  def embeddings_requests_without_dimensions
    a_request(:post, "#{base_url}/embeddings").with { |request| !JSON.parse(request.body).key?("dimensions") }
  end

  describe "EMBEDDING_NAME_HINT" do
    %w[intfloat/e5-large-v2 multilingual-e5-small thenlper/gte-base gte-Qwen2-7B-instruct e5:latest
       library/gte:Q4_K_M bge-m3 nomic-embed-text all-MiniLM-L6-v2].each do |name|
      it "takes #{name} for a likely embedding model" do
        expect(name).to match(described_class::EMBEDDING_NAME_HINT)
      end
    end

    %w[llama-3-e5f2 qwen-gtex gemma3-27b gpt-4o].each do |name|
      it "does not take #{name} for one" do
        expect(name).not_to match(described_class::EMBEDDING_NAME_HINT)
      end
    end
  end

  it "wraps the verdict in a ServiceResult" do
    mock_llm_embeddings_response(base_url)

    result = service.detect("bge-m3")

    expect(result).to be_success
    expect(result.result).to be_supported
  end

  # Only :unsupported blocks, so downgrading a definite verdict to :unknown on
  # a transient failure would quietly make a rejected model usable again.
  it "does not overwrite a definite verdict with an inconclusive probe" do
    create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                    state: "unsupported", source: "probe", checked_at: 1.day.ago)
    mock_llm_embeddings_response(base_url, response_code: 500)

    service.detect("bge-m3")

    expect(embeddings_verdict("bge-m3")).to be_unsupported
  end

  it "never overwrites an administrator's assertion" do
    create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                    state: "supported",
                                    source: "admin", checked_at: 1.day.ago)
    mock_llm_embeddings_response(base_url, response_code: 404)

    verdict = service.detect("bge-m3").result

    expect(verdict).to be_source_admin
    expect(verdict).to be_supported
  end

  it "adopts a verdict that appeared while its own probe was in flight" do
    probe = instance_double(Llm::Probes::EmbeddingsProbe)
    allow(Llm::Probes::EmbeddingsProbe).to receive(:new).and_return(probe)
    allow(probe).to receive(:call) do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                      state: "unknown",
                                      source: "probe")
      { embeddings: Llm::Probes::EmbeddingsProbe::Result.new(state: :supported, detail: { "dimensions" => 4 }) }
    end

    service.detect("bge-m3")

    expect(provider.capability_verdicts.for_model("bge-m3").for_capability(:embeddings).count).to eq(1)
    expect(embeddings_verdict("bge-m3")).to be_supported
  end

  context "when a refresh discards the verdict between its claim and its lock" do
    before do
      mock_llm_embeddings_response(base_url)
      allow(provider.capability_verdicts).to receive(:insert_all).and_wrap_original do |original, rows, **options|
        original.call(rows, **options).tap do
          LlmCapabilityVerdict.where(inference_provider: provider, model_id: "bge-m3").delete_all
        end
      end
    end

    it "records nothing for that model" do
      result = service.detect("bge-m3")

      expect(result).to be_success
      expect(result.result).to be_nil
      expect(provider.capability_verdicts.for_model("bge-m3")).to be_empty
    end

    it "carries on with the rest of the batch" do
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")

      recorded = service.detect_likely_embedding_models.result

      expect(recorded.map(&:model_id)).to eq(["nomic-embed-text"])
      expect(recorded.first).to be_supported
    end
  end

  context "when a refresh discards the verdict right after it is read" do
    def delete_verdict_after_first_read(&)
      deleted = false
      delete_once = lambda do |*, payload|
        next if deleted || !payload[:sql].start_with?('SELECT "llm_capability_verdicts".*')

        deleted = true
        LlmCapabilityVerdict.where(inference_provider: provider, model_id: "bge-m3").delete_all
      end

      ActiveSupport::Notifications.subscribed(delete_once, "sql.active_record", &)
    end

    it "has already locked the row it records against" do
      mock_llm_embeddings_response(base_url)

      expect { delete_verdict_after_first_read { service.detect("bge-m3") } }.not_to raise_error
    end
  end

  describe "whether a model accepts a vector size" do
    def refuse_dimensions
      stub_request(:post, "#{base_url}/embeddings")
        .with { |request| JSON.parse(request.body).key?("dimensions") }
        .to_return(status: 400, headers: { "Content-Type" => "application/json" },
                   body: { error: { message: "This model does not support specifying dimensions." } }.to_json)
    end

    it "records that a model answers at the size asked for" do
      mock_llm_embeddings_response(base_url, answer_with_dimensions_from_request: true)

      service.detect("bge-m3")

      expect(custom_dimensions_verdict("bge-m3")).to have_attributes(state: "supported", source: "probe")
    end

    it "records that a model answers at its own size regardless" do
      mock_llm_embeddings_response(base_url)

      service.detect("bge-m3")

      expect(custom_dimensions_verdict("bge-m3")).to have_attributes(state: "unsupported", source: "probe")
    end

    it "records a refusal" do
      mock_llm_embeddings_response(base_url)
      refuse_dimensions

      verdict = service.detect("bge-m3").result

      expect(verdict).to be_supported
      expect(custom_dimensions_verdict("bge-m3")).to be_unsupported
    end

    it "does not ask a model that produced no vector" do
      mock_llm_embeddings_response(base_url, response_code: 400)

      service.detect("bge-m3")

      expect(a_request(:post, "#{base_url}/embeddings")).to have_been_made.once
      expect(custom_dimensions_verdict("bge-m3")).to be_nil
    end

    it "spends no probe on a model an administrator ruled on" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "custom_dimensions",
                                      state: "supported", source: "admin")
      mock_llm_embeddings_response(base_url)
      refuse_dimensions

      service.detect("bge-m3")

      expect(a_request(:post, "#{base_url}/embeddings").with { |request| JSON.parse(request.body).key?("dimensions") })
        .not_to have_been_made
      expect(custom_dimensions_verdict("bge-m3")).to be_supported
    end

    it "is asked of the likely embedding models in the background too" do
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
      mock_llm_embeddings_response(base_url)
      refuse_dimensions

      service.detect_likely_embedding_models

      expect(provider.capability_verdicts.for_capability(:custom_dimensions).pluck(:model_id, :state))
        .to contain_exactly(%w[bge-m3 unsupported], %w[nomic-embed-text unsupported])
    end
  end

  describe "#detect_dimensions" do
    before do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                      state: "supported", source: "admin")
      mock_llm_embeddings_response(base_url, dimensions: 4, answer_with_dimensions_from_request: true)
    end

    it "probes a model an administrator declared an embedding model" do
      service.detect_dimensions("bge-m3")

      expect(custom_dimensions_verdict("bge-m3")).to have_attributes(state: "supported", source: "probe")
    end

    it "keeps the administrator's verdict, adding the measured dimensions" do
      service.detect_dimensions("bge-m3")

      expect(embeddings_verdict("bge-m3")).to have_attributes(state: "supported", source: "admin", dimensions: 4)
      expect(provider.models.find_by!(external_id: "bge-m3").dimensions).to eq(4)
    end
  end

  describe "#detect_likely_embedding_models" do
    before { mock_llm_embeddings_response(base_url) }

    it "probes only the models whose names suggest they embed" do
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
      create(:llm_model, inference_provider: provider, external_id: "solar-10.7b-v1.0-4e5f9c")

      service.detect_likely_embedding_models

      expect(embeddings_verdicts.pluck(:model_id)).to contain_exactly("bge-m3", "nomic-embed-text")
    end

    it "probes only models whose name suggests they embed" do
      create(:llm_model, inference_provider: provider, external_id: "llama4-70b-instruct")
      create(:llm_model, inference_provider: provider, external_id: "gte-large")

      service.detect_likely_embedding_models

      expect(embeddings_verdicts.pluck(:model_id)).to contain_exactly("bge-m3", "gte-large")
    end

    it "spends no probe on a model an administrator ruled on" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", state: "unsupported", source: "admin")

      service.detect_likely_embedding_models

      expect(a_request(:post, "#{base_url}/embeddings").with(body: hash_including("model" => "bge-m3")))
        .not_to have_been_made
      expect(embeddings_verdict("bge-m3")).to have_attributes(source: "admin")
    end

    it "leaves out a model the server has withdrawn" do
      create(:llm_model, :withdrawn, inference_provider: provider, external_id: "nomic-embed-text")

      service.detect_likely_embedding_models

      expect(embeddings_verdicts.pluck(:model_id)).to eq(["bge-m3"])
    end

    it "stops the batch when the server has no embeddings route at all" do
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
      request = mock_llm_embeddings_response(base_url, response_code: 404)

      service.detect_likely_embedding_models

      expect(request).to have_been_made.once
    end

    [429, 401, 403, 500, 503].each do |status|
      it "stops the batch when the server answers #{status} for every model" do
        create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
        request = mock_llm_embeddings_response(base_url, response_code: status)

        service.detect_likely_embedding_models

        expect(request).to have_been_made.once
      end
    end

    it "stops the batch when the server does not answer in time" do
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
      request = stub_request(:post, "#{base_url}/embeddings").to_raise(Net::ReadTimeout)

      service.detect_likely_embedding_models

      expect(request).to have_been_made.once
    end

    it "stops the batch when the server refuses the connection" do
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
      request = stub_request(:post, "#{base_url}/embeddings").to_raise(Errno::ECONNREFUSED)

      service.detect_likely_embedding_models

      expect(request).to have_been_made.once
    end

    it "carries on past a model the server refuses" do
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
      request = mock_llm_embeddings_response(base_url, response_code: 400)

      service.detect_likely_embedding_models

      expect(request).to have_been_made.twice
    end

    %w[supported unsupported].each do |state|
      it "skips a model an earlier probe found #{state}" do
        create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
        create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings", state:,
                                        source: "probe", checked_at: 1.day.ago)
        mock_llm_embeddings_response(base_url)

        recorded = service.detect_likely_embedding_models.result

        expect(recorded.map(&:model_id)).to eq(["nomic-embed-text"])
        expect(a_request(:post, "#{base_url}/embeddings").with(body: hash_including("model" => "bge-m3")))
          .not_to have_been_made
      end
    end

    it "probes again a model an earlier probe could not answer more than a day ago" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                      state: "unknown",
                                      source: "probe", checked_at: 2.days.ago, detail: { "reason" => "unexpected_body" })

      service.detect_likely_embedding_models

      expect(embeddings_verdict("bge-m3")).to be_supported
    end

    %w[unexpected_body http_422 parse_error].each do |reason|
      it "leaves a model alone for a day after a probe could not answer for it (#{reason})" do
        create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                        state: "unknown", source: "probe", checked_at: 1.hour.ago, detail: { "reason" => reason })
        request = mock_llm_embeddings_response(base_url)

        service.detect_likely_embedding_models

        expect(request).not_to have_been_made
        expect(embeddings_verdict("bge-m3")).to be_unknown
      end
    end

    %w[timeout_error connection_error http_408 http_429 http_503].each do |reason|
      it "probes again on the next run a model the server as a whole could not answer for (#{reason})" do
        create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                        state: "unknown", source: "probe", checked_at: 1.hour.ago, detail: { "reason" => reason })

        service.detect_likely_embedding_models

        expect(embeddings_verdict("bge-m3")).to be_supported
      end
    end

    it "reaches the models behind a full batch of ones the probe could not answer for" do
      stuck_ids = Array.new(described_class::BACKGROUND_LIMIT) { |index| "embed-#{index}" }
      stuck_ids.each do |external_id|
        create(:llm_model, inference_provider: provider, external_id:)
        create(:llm_capability_verdict, inference_provider: provider, model_id: external_id, capability: "embeddings",
                                        state: "unknown", source: "probe", checked_at: 1.hour.ago,
                                        detail: { "reason" => "unexpected_body" })
      end
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")

      service.detect_likely_embedding_models

      expect(embeddings_verdict("nomic-embed-text")).to be_supported
    end

    it "fills the batch with models that still need an answer" do
      create(:llm_capability_verdict, inference_provider: provider, model_id: "bge-m3", capability: "embeddings",
                                      state: "supported", source: "probe", checked_at: 1.day.ago)
      pending_ids = Array.new(described_class::BACKGROUND_LIMIT) { |index| "embed-#{index}" }
      pending_ids.each { |external_id| create(:llm_model, inference_provider: provider, external_id:) }

      service.detect_likely_embedding_models

      expect(provider.capability_verdicts.for_model(pending_ids).for_capability(:embeddings).count)
        .to eq(described_class::BACKGROUND_LIMIT)
    end

    it "stops the batch even where a verdict settled during the probe survives the 404" do
      create(:llm_model, inference_provider: provider, external_id: "nomic-embed-text")
      request = stub_request(:post, "#{base_url}/embeddings").to_return do
        provider.capability_verdicts.find_or_create_by!(model_id: "bge-m3", capability: "embeddings") do |verdict|
          verdict.assign_attributes(state: "supported", source: "admin", checked_at: Time.current)
        end
        { status: 404, headers: { "Content-Type" => "application/json" }, body: "{}" }
      end

      service.detect_likely_embedding_models

      expect(request).to have_been_made.once
      expect(embeddings_verdict("bge-m3")).to be_supported
    end

    it "records nothing for a provider deleted while the probe ran" do
      probe = instance_double(Llm::Probes::EmbeddingsProbe)
      allow(Llm::Probes::EmbeddingsProbe).to receive(:new).and_return(probe)
      allow(probe).to receive(:call) do
        InferenceProvider.find(provider.id).destroy!
        { embeddings: Llm::Probes::EmbeddingsProbe::Result.new(state: :supported, detail: { "dimensions" => 4 }),
          custom_dimensions: Llm::Probes::EmbeddingsProbe::Result.new(state: :supported, detail: { "dimensions" => 3 }) }
      end

      recorded = service.detect_likely_embedding_models.result

      expect(recorded).to be_empty
      expect(LlmCapabilityVerdict.count).to eq(0)
    end

    it "spends no more than BACKGROUND_LIMIT requests" do
      (described_class::BACKGROUND_LIMIT + 5).times do |index|
        create(:llm_model, inference_provider: provider, external_id: "embed-#{index}")
      end
      mock_llm_embeddings_response(base_url)

      service.detect_likely_embedding_models

      expect(embeddings_requests_without_dimensions).to have_been_made.times(described_class::BACKGROUND_LIMIT)
    end
  end
end
