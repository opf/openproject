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

module Admin::Import::Jira::ImportRuns
  class BatchStatusComponent < Primer::Component
    include OpPrimer::ComponentHelpers
    include Admin::Import::Jira::ImportRunsHelper

    JOB_PRIORITY_FOR_IN_PROGRESS_STAGE = Hash.new(2).merge(running: 0, succeeded: 3)

    STAGES = [
      { number: 1, icon: :gear },
      { number: 2, icon: :project },
      { number: 3, icon: :people },
      { number: 4, icon: :"person-add" },
      { number: 5, icon: :tools },
      { number: 6, icon: :"op-include-projects" },
      { number: 7, icon: :versions },
      { number: 8, icon: :"op-work-packages" },
      { number: 9, icon: :"arrow-both" },
      { number: 10, icon: :link },
      { number: 11, icon: :history },
      { number: 12, icon: :clock },
      { number: 13, icon: :paperclip }
    ].freeze

    def initialize(batch:)
      super()
      @batch = batch
    end

    # rubocop:disable-next Metrics/AbcSize, Metrics/PerceivedComplexity
    def call
      return if @batch.blank?

      batch_jobs = @batch._record.jobs.order(:created_at, :id).group_by(&:labels)
      flex_layout(style: "gap: 8px;") do |flex|
        STAGES.each do |stage|
          stage_jobs = batch_jobs[Array("stage_#{stage[:number]}")] || []
          stage_jobs_count = stage_jobs.count
          job_count_by_status = stage_jobs.each_with_object(Hash.new(0)) do |job, hash|
            hash[job.status] += 1
          end
          stage_in_progress = job_count_by_status[:running] > 0 || job_count_by_status[:queued] > 0
          stage_discarded = job_count_by_status[:discarded] > 0 && job_count_by_status[:running] == 0
          stage_succeeded = job_count_by_status.keys == [:succeeded] && job_count_by_status[:succeeded] > 0
          flex.with_row do
            render(Primer::Beta::BorderBox.new) do |box|
              box.with_header(display: :flex, align_items: :center, justify_content: :space_between,
                              test_selector: "stage-header-#{stage[:number]}") do
                concat(render(Primer::Box.new(display: :flex, align_items: :center, style: "gap: 8px;")) do
                  concat(render(Primer::Beta::Counter.new(count: stage[:number])))
                  concat(render(Primer::Beta::Octicon.new(icon: stage[:icon], color: :muted)))
                  concat(render(Primer::Beta::Text.new(font_weight: :bold)) do
                    I18n.t(:"admin.jira.run.wizard.stages.#{stage[:number]}.title")
                  end)
                  if stage_jobs_count > 0
                    concat(render(Primer::Beta::Text.new(color: :muted, font_size: :small)) do
                      I18n.t(:"admin.jira.run.wizard.parts.jobs", count: stage_jobs_count)
                    end)
                  end
                end)
                concat(render(Primer::Box.new(display: :flex, align_items: :center, style: "gap: 8px;")) do
                  if stage_jobs_count == 0
                    concat(stage_progress_bar(job_count_by_status, stage_jobs_count))
                  elsif stage_succeeded
                    concat(render(Primer::Beta::Octicon.new(icon: :"check-circle-fill", color: :success)))
                    concat(render(Primer::Beta::Text.new(color: :success)) do
                      I18n.t(:"admin.jira.run.wizard.stage_succeeded_label")
                    end)
                    concat(stage_progress_bar(job_count_by_status, stage_jobs_count))
                  elsif stage_in_progress
                    concat(render(Primer::Beta::Spinner.new(size: :small, style: "margin-bottom: -2px; margin-right: 5px")))
                    concat(render(Primer::Beta::Text.new(color: :muted)) do
                      "#{I18n.t(:"admin.jira.run.wizard.stage_in_progress_label")}: " \
                        "#{job_count_by_status[:succeeded]}/#{stage_jobs_count}"
                    end)
                    concat(stage_failed_count(job_count_by_status))
                    concat(stage_progress_bar(job_count_by_status, stage_jobs_count))
                  elsif stage_discarded
                    concat(render(Primer::Beta::Octicon.new(**job_status_icon(:discarded))))
                    concat(render(Primer::Beta::Text.new(color: :muted)) do
                      "#{I18n.t(:"admin.jira.run.wizard.stage_discarded_label")}: " \
                        "#{job_count_by_status[:succeeded]}/#{stage_jobs_count}"
                    end)
                    concat(stage_failed_count(job_count_by_status))
                    concat(stage_progress_bar(job_count_by_status, stage_jobs_count))
                  end
                end)
              end
              if stage_discarded
                stage_jobs.find_all { |job| job.status == :discarded }.each do |job|
                  box.with_row do
                    render(Admin::Import::Jira::ImportRuns::JobStatusComponent.new(job:))
                  end
                  box.with_row(bg: :danger) do
                    flex_layout(style: "gap: 16px;") do |flex|
                      flex.with_row do
                        render(Primer::OpenProject::CollapsibleSection.new(collapsed: true)) do |section|
                          section.with_title(font_size: :small) do
                            concat(render(Primer::Beta::Text.new(color: :danger, font_weight: :bold)) do
                              "#{I18n.t(:"admin.jira.run.wizard.stage_job_error")}: "
                            end)
                            concat(render(Primer::Beta::Text.new) { job.error.to_s })
                          end
                          section.with_collapsible_content do
                            full_backtrace = job.executions.order(created_at: :desc).limit(1).pick(:error_backtrace)
                            full_backtrace_html_id_prefix = "job-#{job.id}-full-trace"
                            if full_backtrace.present?
                              app_backtrace = Rails.backtrace_cleaner.clean(full_backtrace)
                              app_backtrace_html_id_prefix = "job-#{job.id}-application-trace"
                              render(Primer::Beta::BorderBox.new(bg: :subtle, p: 3, border: true, border_radius: 2)) do |box|
                                box.with_row do
                                  # TODO: set label to useful for screen readers text.
                                  render(Primer::Alpha::UnderlinePanels.new(label: "")) do |component|
                                    component.with_tab(selected: true, id: "#{app_backtrace_html_id_prefix}-tab") do |tab|
                                      tab.with_text { I18n.t(:"admin.jira.run.wizard.application_trace") }
                                      tab.with_panel(p: 3) do
                                        flex_layout(style: "gap: 16px;") do |flex|
                                          flex.with_row do
                                            app_backtrace.each_with_index do |item, index|
                                              concat(render(Primer::Box.new(display: :flex, style: "gap: 8px;")) do
                                                render(Primer::Beta::Text.new(font_weight: :semibold)) { "#{index + 1}. " } +
                                                  render(Primer::Beta::Text.new) { item }
                                              end)
                                            end
                                          end
                                          flex.with_row do
                                            render(
                                              Primer::Beta::ClipboardCopyButton.new(
                                                id: "#{app_backtrace_html_id_prefix}-copy-button",
                                                aria: { label: I18n.t(:"admin.jira.run.wizard.copy_application_trace") },
                                                value: [job.error.to_s, *app_backtrace].join("\n")
                                              )
                                            )
                                          end
                                        end
                                      end
                                    end
                                    component.with_tab(selected: false, id: "#{full_backtrace_html_id_prefix}-tab") do |tab|
                                      tab.with_text { I18n.t(:"admin.jira.run.wizard.full_trace") }
                                      tab.with_panel(p: 3) do
                                        flex_layout(style: "gap: 16px;") do |flex|
                                          flex.with_row do
                                            full_backtrace.each_with_index do |item, index|
                                              concat(render(Primer::Box.new(display: :flex, style: "gap: 8px;")) do
                                                render(Primer::Beta::Text.new(font_weight: :semibold)) { "#{index + 1}. " } +
                                                  render(Primer::Beta::Text.new) { item }
                                              end)
                                            end
                                          end
                                          flex.with_row do
                                            render(
                                              Primer::Beta::ClipboardCopyButton.new(
                                                id: "#{full_backtrace_html_id_prefix}-copy-button",
                                                aria: { label: I18n.t(:"admin.jira.run.wizard.copy_full_trace") },
                                                value: [job.error.to_s, *full_backtrace].join("\n")
                                              )
                                            )
                                          end
                                        end
                                      end
                                    end
                                  end
                                end
                              end
                            end
                          end
                        end
                      end
                    end
                  end
                end
              end
              if stage_in_progress
                failed_jobs, other_jobs = in_display_order(stage_jobs).partition { it.status == :discarded }
                shown_jobs = failed_jobs + (other_jobs.size == 5 ? other_jobs : other_jobs.first(4))
                shown_jobs.each do |job|
                  box.with_row(test_selector: "job-row") do
                    concat(render(Admin::Import::Jira::ImportRuns::JobStatusComponent.new(job:)))
                    concat(job_error(job)) if job.status == :discarded
                  end
                end
                remaining_projects_line = remaining_projects_line(stage, stage_jobs, shown_jobs)
                box.with_row { remaining_projects_line } if remaining_projects_line
              end
            end
          end
        end
      end
    end

    private

    def remaining_projects_line(stage, stage_jobs, shown_jobs)
      unfinished_jobs = stage_jobs.reject { it.status == :succeeded }
      pending_projects = (jira_project_ids(unfinished_jobs) - jira_project_ids(shown_jobs))
      return if pending_projects.empty?

      render(Primer::Beta::Text.new(color: :muted, test_selector: "stage-remaining-projects-#{stage[:number]}")) do
        I18n.t(:"admin.jira.run.wizard.stages.#{stage[:number]}.rest_line_text", count: pending_projects.size)
      end
    end

    def in_display_order(stage_jobs)
      stage_jobs.sort_by { |job| [JOB_PRIORITY_FOR_IN_PROGRESS_STAGE[job.status], job.last_status_at, job.id] }
    end

    def jira_project_ids(jobs)
      jobs.filter_map { |job| job.serialized_params.dig("arguments", 1) }.to_set
    end

    def stage_progress_bar(job_count_by_status, stage_jobs_count)
      succeeded_percentage = stage_percentage(job_count_by_status[:succeeded], stage_jobs_count)
      discarded_percentage = stage_percentage(job_count_by_status[:discarded], stage_jobs_count)
      render(Primer::Beta::ProgressBar.new(size: :default, style: "min-width: 300px;")) do |bar|
        bar.with_item(percentage: succeeded_percentage)
        bar.with_item(percentage: discarded_percentage, bg: :danger_emphasis)
      end
    end

    def stage_percentage(count, total)
      return 0 if total.zero?

      count * 100.0 / total
    end

    def stage_failed_count(job_count_by_status)
      failed_count = job_count_by_status[:discarded]
      return if failed_count.zero?

      render(Primer::Beta::Text.new(color: :muted, test_selector: "stage-failed-count")) do
        "· #{I18n.t(:"admin.jira.run.wizard.stage_failed_count", count: failed_count)}"
      end
    end

    def job_error(job)
      message = "#{I18n.t(:"admin.jira.run.wizard.stage_job_error")}: #{job.error}"
      render(Primer::Beta::Truncate.new(font_size: :small, mt: 1, test_selector: "job-error")) do |component|
        component.with_item(title: message, color: :danger) { message }
      end
    end
  end
end
