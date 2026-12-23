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
  let(:batch_record) { GoodJob::BatchRecord.create! }
  let(:batch) { GoodJob::Batch.new(_record: batch_record) }
  let(:component) { described_class.new(batch:) }

  def create_stage_job(status, stage: 5, project: nil)
    GoodJob::Job.create!(
      batch_id: batch_record.id,
      labels: ["stage_#{stage}"],
      serialized_params: Import::JiraCreateTypesJob.new(*[1, project].compact).serialize,
      **job_status_attributes(status)
    )
  end

  def job_status_attributes(status)
    case status
    when :succeeded then { performed_at: 1.minute.ago, finished_at: Time.current }
    when :discarded then { performed_at: 1.minute.ago, finished_at: Time.current, error: "RuntimeError: Something broke" }
    when :running then { performed_at: 1.minute.ago }
    when :queued then {}
    end
  end

  describe "STAGES" do
    it "has 13 stages" do
      expect(described_class::STAGES.size).to eq(13)
    end

    it "includes the history stage for migration journals" do
      history_stage = described_class::STAGES.find { |s| s[:icon] == :history }

      expect(history_stage).to eq({ number: 11, icon: :history })
    end

    it "has consecutive stage numbers from 1 to 13" do
      numbers = described_class::STAGES.pluck(:number)

      expect(numbers).to eq((1..13).to_a)
    end
  end

  describe "line for the remaining projects of a running stage" do
    let(:stage) { 8 }
    let(:shown_jobs_projects) { [10, 11, 12, 13] } # 4 jobs running jobs are shown in full detail
    let(:succeeded_jobs_projects) { [] }

    before do
      shown_jobs_projects.each { create_stage_job(:running, stage:, project: it) }
      hidden_jobs_projects.each { create_stage_job(:queued, stage:, project: it) }
      succeeded_jobs_projects.each { create_stage_job(:succeeded, stage:, project: it) }
    end

    subject(:remaining_projects) do
      render_inline(component)
      find_test_selector("stage-remaining-projects-8")
    end

    context "with jobs of projects that have no row" do
      let(:hidden_jobs_projects) { [12, 14, 15] }

      it "counts only the projects without a row" do
        expect(remaining_projects).to have_text("Creating work packages for 2 more projects")
      end
    end

    context "with several jobs of the same project left" do
      let(:hidden_jobs_projects) { [14, 14] }

      it "counts the project once" do
        expect(remaining_projects).to have_text("Creating work packages for 1 more project")
      end
    end

    context "with a job that runs for the whole import" do
      let(:hidden_jobs_projects) { [nil, 14] }

      it "counts only the jobs of projects" do
        expect(remaining_projects).to have_text("Creating work packages for 1 more project")
      end
    end

    context "with all hidden jobs belonging to projects that have a row" do
      let(:hidden_jobs_projects) { [10, 11, 12] }

      it "shows no line" do
        render_inline(component)
        expect(page).to have_no_test_selector("stage-remaining-projects-8")
      end
    end

    context "with a stage whose jobs all run for the whole import" do
      let(:stage) { 5 }
      let(:shown_jobs_projects) { [nil, nil, nil, nil] }
      let(:hidden_jobs_projects) { [nil, nil] }

      it "shows no line" do
        render_inline(component)
        expect(page).to have_no_test_selector("stage-remaining-projects-5")
      end
    end

    context "with hidden jobs that have already succeeded" do
      let(:hidden_jobs_projects) { [14, 15] }
      let(:succeeded_jobs_projects) { [16, 17] }

      it "counts only projects with unfinished jobs" do
        expect(remaining_projects).to have_text("Creating work packages for 2 more projects")
      end
    end

    context "when a project has finished and unfinished jobs" do
      let(:hidden_jobs_projects) { [14] }
      let(:succeeded_jobs_projects) { [14, 15] }

      it "counts as unfinished" do
        expect(remaining_projects).to have_text("Creating work packages for 1 more project")
      end
    end

    context "with only succeeded hidden jobs" do
      let(:hidden_jobs_projects) { [] }
      let(:succeeded_jobs_projects) { [14, 15] }

      it "shows no line" do
        render_inline(component)
        expect(page).to have_no_test_selector("stage-remaining-projects-8")
      end
    end
  end

  describe "job rows of a running stage" do
    subject(:job_rows) do
      statuses.each { create_stage_job(it) }
      render_inline(component)
      page.all(test_selector("job-row"))
    end

    def failed_rows = job_rows.map { it.has_selector?(test_selector("job-error")) }

    context "with failed and running jobs" do
      let(:statuses) { %i[running running discarded running running running running discarded] }

      it "shows the failed jobs first, followed by up to 4 running jobs" do
        expect(failed_rows).to eq([true, true, false, false, false, false])
      end

      it "shows the error of a failed job in its row" do
        expect(job_rows.first).to have_test_selector("job-error", text: "Error: RuntimeError: Something broke")
      end
    end

    context "with more than 4 failed jobs" do
      let(:statuses) { %i[discarded discarded discarded discarded discarded running] }

      it "shows all failed jobs" do
        expect(failed_rows).to eq([true, true, true, true, true, false])
      end
    end

    context "with exactly 5 running jobs" do
      let(:statuses) { %i[running running running running running] }

      it "shows all of them without errors" do
        expect(failed_rows).to eq([false, false, false, false, false])
      end
    end

    context "with more than 5 running jobs" do
      let(:statuses) { %i[running running running running running running] }

      it "shows 4 of them" do
        expect(failed_rows).to eq([false, false, false, false])
      end
    end
  end

  describe "stage header" do
    subject(:stage_header) do
      statuses.each { create_stage_job(it) }
      render_inline(component)
      find_test_selector("stage-header-5")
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
