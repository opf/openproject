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

require "rails_helper"

RSpec.describe Admin::Import::Jira::ImportRuns::BatchStatusComponent, type: :component do
  describe "#remaining_projects_count" do
    subject(:component) { described_class.new(batch: nil) }

    def job(*arguments)
      instance_double(GoodJob::Job, serialized_params: { "arguments" => arguments })
    end

    it "counts the projects of a stage that have no job on display" do
      jobs = [job(1, 10), job(1, 10), job(1, 11), job(1, 12), job(1, 12)]

      expect(component.remaining_projects_count(jobs, jobs.first(4))).to eq(0)
      expect(component.remaining_projects_count(jobs, jobs.first(2))).to eq(2)
    end

    it "counts a project once however many jobs of it are left" do
      jobs = [job(1, 10), job(1, 10), job(1, 10)]

      expect(component.remaining_projects_count(jobs, [])).to eq(1)
    end

    it "ignores jobs that run for the whole import rather than one project" do
      jobs = [job(1), job(1, 10)]

      expect(component.remaining_projects_count(jobs, [])).to eq(1)
      expect(component.remaining_projects_count(jobs, [jobs.second])).to eq(0)
    end
  end

  describe "stage header" do
    subject(:stage_header) do
      statuses.each { create_stage_job(it) }
      render_inline(component)
      find_test_selector("stage-header-5")
    end

    let(:batch_record) { GoodJob::BatchRecord.create! }
    let(:batch) { GoodJob::Batch.new(_record: batch_record) }
    let(:component) { described_class.new(batch:) }

    def create_stage_job(status)
      GoodJob::Job.create!(
        batch_id: batch_record.id,
        labels: ["stage_5"],
        serialized_params: Import::JiraCreateTypesJob.new(1).serialize,
        **job_status_attributes(status)
      )
    end

    def job_status_attributes(status)
      case status
      when :succeeded then { performed_at: 1.minute.ago, finished_at: Time.current }
      when :discarded then { performed_at: 1.minute.ago, finished_at: Time.current, error: "RuntimeError: Something broke" }
      when :running then { performed_at: 1.minute.ago }
      end
    end

    context "without jobs" do
      let(:statuses) { [] }

      it "shows an empty bar" do
        expect(stage_header).to have_css(".Progress-item.color-bg-success-emphasis[style*='width: 0%']")
        expect(stage_header).to have_css(".Progress-item.color-bg-danger-emphasis[style*='width: 0%']")
      end
    end

    context "with all jobs succeeded" do
      let(:statuses) { %i[succeeded succeeded succeeded succeeded] }

      it "shows a full bar in the success color" do
        expect(stage_header).to have_css(".Progress-item.color-bg-success-emphasis[style*='width: 100.0%']")
        expect(stage_header).to have_css(".Progress-item.color-bg-danger-emphasis[style*='width: 0.0%']")
      end

      it "shows no failed count" do
        expect(stage_header).to have_no_test_selector("stage-failed-count")
      end
    end

    context "with jobs still running and none failed" do
      let(:statuses) { %i[succeeded running] }

      it "shows no failed count" do
        expect(stage_header).to have_no_test_selector("stage-failed-count")
      end
    end

    context "with failed jobs while other jobs are still running" do
      let(:statuses) { %i[succeeded succeeded discarded running] }

      it "shows the succeeded share in the success color and the failed in the danger color" do
        expect(stage_header).to have_css(".Progress-item.color-bg-success-emphasis[style*='width: 50.0%']")
        expect(stage_header).to have_css(".Progress-item.color-bg-danger-emphasis[style*='width: 25.0%']")
      end

      it "shows the number of failed jobs" do
        expect(stage_header).to have_test_selector("stage-failed-count", text: "1 failed")
      end
    end

    context "with failed jobs after all jobs have stopped" do
      let(:statuses) { %i[succeeded succeeded succeeded discarded] }

      it "shows the succeeded share in the success color and the failed in the danger color" do
        expect(stage_header).to have_css(".Progress-item.color-bg-success-emphasis[style*='width: 75.0%']")
        expect(stage_header).to have_css(".Progress-item.color-bg-danger-emphasis[style*='width: 25.0%']")
      end

      it "shows the number of failed jobs" do
        expect(stage_header).to have_test_selector("stage-failed-count", text: "1 failed")
      end
    end
  end

  describe "jobs shown for a stage in progress", with_good_job_batches: [Import::JiraCreateProjectWorkPackagesJob] do
    let(:jira_import) { create(:jira_import, jira: create(:jira), author: create(:admin)) }
    let(:jira_projects) do
      %w[A B C D E F G].index_with { |name| create(:jira_project, jira_import:, payload: { "name" => name }) }
    end
    let(:batch) do
      GoodJob::Batch.enqueue do
        jira_projects.each_value do |jira_project|
          Import::JiraCreateProjectWorkPackagesJob
            .set(good_job_labels: ["stage_8"])
            .perform_later(jira_import.id, jira_project.id)
        end
      end
    end
    let(:shown_projects) { page.text.scan(/Create work packages for '(\w)'/).flatten }

    def job_for(project_name)
      batch._record.jobs.find { |job| job.serialized_params["arguments"].last == jira_projects[project_name].id }
    end

    def start_job(project_name, performed_at)
      job_for(project_name).update!(performed_at:)
    end

    def finish_jobs(*project_names, error: nil)
      project_names.each { |name| job_for(name).update!(finished_at: Time.current, error:) }
    end

    context "when more than four jobs are running" do
      before do
        start_job("B", 2.minutes.ago)
        start_job("C", 4.minutes.ago)
        start_job("E", 1.minute.ago)
        start_job("F", 5.minutes.ago)
        start_job("G", 3.minutes.ago)
      end

      it "keeps the four that started first when another one starts" do
        start_job("A", Time.current)
        render_inline(described_class.new(batch:))

        expect(shown_projects).to eq(%w[F C G B])
      end

      it "replaces a finished job with the next running one, below the others" do
        finish_jobs("C")
        render_inline(described_class.new(batch:))

        expect(shown_projects).to eq(%w[F G B E])
      end
    end

    context "when fewer than four jobs are running" do
      before do
        start_job("C", 1.minute.ago)
        start_job("F", 2.minutes.ago)
      end

      it "fills up with waiting jobs in a fixed order" do
        next_waiting_projects = %w[A B D E G].min_by(2) { |name| job_for(name).id }
        render_inline(described_class.new(batch:))

        expect(shown_projects).to eq(["F", "C", *next_waiting_projects])
      end
    end

    context "when a failed job is retried" do
      before do
        finish_jobs("A", "B", "C", "D", "E", "F")
        finish_jobs("G", error: "StandardError: Failed")
        batch.retry
      end

      it "shows it before the finished ones" do
        render_inline(described_class.new(batch:))

        expect(shown_projects.first).to eq("G")
      end
    end
  end
end
