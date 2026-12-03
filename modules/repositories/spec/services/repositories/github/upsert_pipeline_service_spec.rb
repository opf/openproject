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

RSpec.describe Repositories::Github::UpsertPipelineService do
  subject(:upsert) { described_class.new.call(check_run, repository:, provider:, merge_requests: [merge_request]) }

  shared_let(:provider) { create(:repository_github_provider) }
  shared_let(:merge_request) { create(:repository_merge_request, provider:, external_id: "1001") }

  let(:repository) { Repositories::WebhookPayload.new({ "id" => 99, "html_url" => "https://github.com/owner/repo" }) }
  let(:check_run_attributes) { {} }
  let(:check_run) { Repositories::WebhookPayload.new(check_run_payload(**check_run_attributes)) }

  def check_run_payload(**attributes)
    {
      "id" => 5001,
      "head_sha" => "abc123",
      "name" => "rspec",
      "status" => "completed",
      "conclusion" => "success",
      "html_url" => "https://github.com/owner/repo/runs/5001",
      "started_at" => "2026-12-01T10:00:00Z",
      "completed_at" => "2026-12-01T10:10:00Z",
      "app" => { "id" => 15368 }
    }.merge(attributes.transform_keys(&:to_s))
  end

  def upsert_check_run(**attributes)
    described_class.new.call(Repositories::WebhookPayload.new(check_run_payload(**attributes)),
                             repository:, provider:, merge_requests: [merge_request])
  end

  def pipeline = Repositories::Pipeline.sole

  it "creates a pipeline for the commit" do
    upsert
    expect(pipeline).to have_attributes(
      provider:,
      repository_user: nil,
      external_id: "abc123",
      external_project_id: "99",
      status: "success",
      web_url: "https://github.com/owner/repo/commit/abc123/checks",
      details_url: "https://github.com/owner/repo/commit/abc123",
      started_at: Time.zone.parse("2026-12-01T10:00:00Z"),
      completed_at: Time.zone.parse("2026-12-01T10:10:00Z"),
      merge_requests: [merge_request]
    )
  end

  it "returns the pipeline" do
    expect(upsert).to eq(pipeline)
  end

  it "creates a job for the check run" do
    upsert
    expect(pipeline.jobs.sole).to have_attributes(
      external_id: "5001",
      external_source_id: "15368",
      name: "rspec",
      stage: "",
      status: "success",
      web_url: "https://github.com/owner/repo/runs/5001",
      started_at: Time.zone.parse("2026-12-01T10:00:00Z"),
      completed_at: Time.zone.parse("2026-12-01T10:10:00Z")
    )
  end

  {
    ["queued", nil] => "pending",
    ["in_progress", nil] => "running",
    %w[completed success] => "success",
    %w[completed neutral] => "success",
    %w[completed failure] => "failed",
    %w[completed timed_out] => "failed",
    %w[completed cancelled] => "canceled",
    %w[completed stale] => "canceled",
    %w[completed skipped] => "skipped",
    %w[completed action_required] => "manual"
  }.each do |(status, conclusion), expected_status|
    context "with status #{status} and conclusion #{conclusion.inspect}" do
      let(:check_run_attributes) { { status:, conclusion: } }

      it "maps the status to #{expected_status}" do
        upsert
        expect(pipeline.jobs.sole.status).to eq(expected_status)
        expect(pipeline.status).to eq(expected_status)
      end
    end
  end

  context "when the check run is updated" do
    before { upsert_check_run(status: "in_progress", conclusion: nil, completed_at: nil) }

    it "updates the job and the pipeline" do
      upsert
      expect(pipeline.jobs.sole).to have_attributes(external_id: "5001", status: "success")
      expect(pipeline.status).to eq("success")
    end
  end

  context "with check runs of several apps for the same commit" do
    before do
      upsert_check_run(id: 6001, name: "lint", app: { "id" => 999 }, status: "completed", conclusion: "failure",
                       started_at: "2026-12-01T09:50:00Z", completed_at: "2026-12-01T09:55:00Z")
    end

    it "adds them as jobs to one pipeline" do
      upsert
      expect(pipeline.jobs.pluck(:external_id)).to contain_exactly("5001", "6001")
    end

    it "lets failures win when aggregating the status" do
      upsert
      expect(pipeline).to have_attributes(status: "failed",
                                          started_at: Time.zone.parse("2026-12-01T09:50:00Z"),
                                          completed_at: Time.zone.parse("2026-12-01T10:10:00Z"))
    end

    context "and one is still running" do
      let(:check_run_attributes) { { status: "in_progress", conclusion: nil, completed_at: nil } }

      it "is not completed" do
        upsert
        expect(pipeline.completed_at).to be_nil
      end
    end
  end

  context "when a failed check is re-run" do
    before do
      upsert_check_run(id: 4001, conclusion: "failure",
                       started_at: "2026-12-01T09:00:00Z", completed_at: "2026-12-01T09:10:00Z")
    end

    it "replaces the job of the earlier run" do
      upsert
      expect(pipeline.jobs.sole.external_id).to eq("5001")
      expect(pipeline.status).to eq("success")
    end

    context "and an event for the earlier run arrives late" do
      it "ignores it" do
        upsert
        upsert_check_run(id: 4001, conclusion: "failure",
                         started_at: "2026-12-01T09:00:00Z", completed_at: "2026-12-01T09:10:00Z")
        expect(pipeline.jobs.sole.external_id).to eq("5001")
        expect(pipeline.status).to eq("success")
      end
    end
  end

  context "with a check run for another commit" do
    before { upsert_check_run(id: 4001, head_sha: "def456") }

    it "creates a separate pipeline" do
      upsert
      expect(Repositories::Pipeline.pluck(:external_id)).to contain_exactly("abc123", "def456")
    end
  end
end
