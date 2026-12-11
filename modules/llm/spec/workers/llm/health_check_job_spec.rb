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

RSpec.describe Llm::HealthCheckJob, with_flag: { llm_connection: true }, with_settings: { llm_features_enabled: true } do
  let(:base_url) { "https://example.com/v1" }

  describe "#perform" do
    context "with the AI features switched on" do
      let!(:provider) { create(:inference_provider, :with_models, base_url:) }

      it "queues a check of the provider without the billed completion, at its own priority" do
        expect { described_class.perform_now }
          .to have_enqueued_job(Llm::CheckProviderHealthJob)
          .with(provider.id, deep: false)
          .at_priority(described_class.priority_number(:low))
      end
    end

    context "with several providers" do
      let!(:first) { create(:inference_provider, :with_models, base_url: "https://first.example/v1") }
      let!(:second) { create(:inference_provider, :with_models, base_url:) }

      it "queues one check per provider" do
        expect { described_class.perform_now }
          .to have_enqueued_job(Llm::CheckProviderHealthJob).with(first.id, deep: false)
          .and have_enqueued_job(Llm::CheckProviderHealthJob).with(second.id, deep: false)
      end
    end

    it "does nothing without a provider" do
      expect { described_class.perform_now }.not_to have_enqueued_job(Llm::CheckProviderHealthJob)
    end

    it "does nothing while the AI features are switched off",
       with_settings: { llm_features_enabled: false } do
      create(:inference_provider, :with_models, base_url:)

      expect { described_class.perform_now }.not_to have_enqueued_job(Llm::CheckProviderHealthJob)
    end

    context "with the feature flag off", with_flag: { llm_connection: false } do
      it "does nothing" do
        create(:inference_provider, :with_models, base_url:)

        expect { described_class.perform_now }.not_to have_enqueued_job(Llm::CheckProviderHealthJob)
      end
    end
  end

  describe ".toggle_cron_job" do
    it "enables the cron once a provider is stored" do
      create(:inference_provider, :with_models, base_url:)

      described_class.toggle_cron_job

      expect(GoodJob::Setting.cron_key_enabled?(described_class::CRON_JOB_KEY)).to be(true)
    end

    it "disables the cron while there is nothing to check",
       with_settings: { llm_features_enabled: false } do
      GoodJob::Setting.cron_key_enable(described_class::CRON_JOB_KEY)

      described_class.toggle_cron_job

      expect(GoodJob::Setting.cron_key_enabled?(described_class::CRON_JOB_KEY)).to be(false)
    end
  end
end
