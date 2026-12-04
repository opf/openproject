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

module Repositories::Github
  # GitHub has no pipelines, but check runs of possibly several apps for a commit. All check runs of a
  # commit form one pipeline, each check run is a job of it.
  class UpsertPipelineService
    CONCLUSION_STATUSES = {
      "failure" => "failed",
      "timed_out" => "failed",
      "cancelled" => "canceled",
      "stale" => "canceled",
      "skipped" => "skipped",
      "action_required" => "manual"
    }.freeze

    def call(check_run, repository:, provider:, merge_requests:)
      pipeline = provider.pipelines.find_or_initialize_by(external_project_id: repository.id.to_s,
                                                          external_id: check_run.head_sha)
      pipeline.transaction do
        pipeline.update!(merge_requests: pipeline.merge_requests | merge_requests,
                         **pipeline_params(pipeline, check_run, repository))
        upsert_job(pipeline, check_run)
        pipeline.update!(aggregated_pipeline_params(pipeline.jobs.reload))
      end
      pipeline
    end

    private

    def pipeline_params(pipeline, check_run, repository)
      commit_url = "#{repository.html_url}/commit/#{check_run.head_sha}"
      {
        web_url: "#{commit_url}/checks",
        details_url: commit_url,
        status: pipeline.status || "created"
      }
    end

    # Re-running a check creates a new check run. Only the latest run of each check is kept as job, so
    # that the pipeline status reflects the current state. Events for older runs can arrive late.
    def upsert_job(pipeline, check_run)
      job = pipeline.jobs.find_or_initialize_by(external_id: check_run.id.to_s)
      job.assign_attributes(job_params(check_run))
      other_runs = other_runs_of_check(pipeline, job)
      return if other_runs.any? { it.started_at > job.started_at }

      other_runs.destroy_all
      job.save!
    end

    def other_runs_of_check(pipeline, job)
      pipeline.jobs.where(external_source_id: job.external_source_id, name: job.name).where.not(id: job.id)
    end

    def job_params(check_run)
      {
        external_source_id: check_run.app.id.to_s,
        name: check_run.name,
        status: job_status(check_run),
        web_url: check_run.html_url,
        started_at: check_run.started_at || Time.current,
        completed_at: check_run.completed_at
      }
    end

    def job_status(check_run)
      case check_run.status
      when "in_progress" then "running"
      when "completed" then CONCLUSION_STATUSES.fetch(check_run.conclusion, "success")
      else "pending"
      end
    end

    def aggregated_pipeline_params(jobs)
      {
        status: aggregated_status(jobs.map(&:status)),
        started_at: jobs.filter_map(&:started_at).min,
        completed_at: (jobs.map(&:completed_at).max if jobs.all?(&:completed_at))
      }
    end

    def aggregated_status(statuses)
      %w[failed running pending manual canceled].find { statuses.include?(it) } ||
        (statuses.all?("skipped") ? "skipped" : "success")
    end
  end
end
