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
  class JobStatusComponent < Primer::Component
    include OpPrimer::ComponentHelpers
    include Admin::Import::Jira::ImportRunsHelper

    def initialize(job:)
      super()
      @job = job
      @active_job = job.active_job
      @progressable = @active_job.respond_to?(:progress)
      if @progressable
        progress = @active_job.progress
        @current = progress[:current]
        @total = progress[:total]
        @percentage = progress[:percentage]
      end
    end

    # rubocop:disable-next Metrics/AbcSize
    def call
      flex_layout(style: "gap: 8px;") do |flex|
        flex.with_row do
          render(Primer::Box.new(display: :flex, align_items: :center, justify_content: :space_between)) do
            concat(render(Primer::Box.new(display: :flex, align_items: :center, style: "gap: 8px;")) do
              concat(render(Primer::Beta::Text.new(font_weight: :bold)) { @active_job.text })
              concat(counter)
            end)
            concat(render(Primer::Box.new(display: :flex, align_items: :center, style: "gap: 8px;")) do
              concat(status_icon)
              concat(progress_bar)
            end)
          end
        end
      end
    end

    private

    def failed? = @job.status == :discarded
    def succeeded? = @job.status == :succeeded
    def show_counter? = @progressable && @total.to_i > 0
    def show_full_bar? = succeeded? || (failed? && !@progressable)

    def counter
      return unless show_counter?

      render(Primer::Beta::Text.new(color: :muted, test_selector: "job-counter")) do
        if failed?
          I18n.t(:"admin.jira.run.wizard.job_stopped", current: @current, total: @total)
        else
          "(#{@current}/#{@total})"
        end
      end
    end

    def status_icon
      if @job.status == :running
        render(OpPrimer::SpinnerIconComponent.new)
      else
        render(Primer::Beta::Octicon.new(**job_status_icon(@job.status)))
      end
    end

    def progress_bar
      progress_percentage = show_full_bar? ? 100 : @percentage
      progress_color = failed? ? :danger_emphasis : :success_emphasis
      render(Primer::Beta::ProgressBar.new(size: :default, style: "min-width: 300px;")) do |c|
        c.with_item(percentage: progress_percentage || 0, bg: progress_color)
      end
    end
  end
end
