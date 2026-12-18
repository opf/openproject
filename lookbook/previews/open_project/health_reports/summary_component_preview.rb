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

module OpenProject::HealthReports
  # @logical_path OpenProject/HealthReports
  class SummaryComponentPreview < ViewComponent::Preview
    def success
      report = fake_report(successes: 1)

      render(HealthReports::SummaryComponent.new(report, report_href: "#", run_checks_href: "#"))
    end

    def warning
      report = fake_report(warnings: 1)

      render(HealthReports::SummaryComponent.new(report, report_href: "#", run_checks_href: "#"))
    end

    def failure
      report = fake_report(failures: 1)

      render(HealthReports::SummaryComponent.new(report, report_href: "#", run_checks_href: "#"))
    end

    # @param successes [Integer]
    # @param warnings [Integer]
    # @param failures [Integer]
    def playground(successes: 0, warnings: 0, failures: 0)
      report = fake_report(successes:, warnings:, failures:)

      render(HealthReports::SummaryComponent.new(report, report_href: "#", run_checks_href: "#"))
    end

    private

    def fake_report(successes: 0, warnings: 0, failures: 0)
      group = HealthReport::ResultGroup.new(key: :foo, results: [])
      HealthReport.new(results: [group], created_at: Time.now).tap do |report|
        successes.times { |i| group.results << HealthReport::Result.success("bar_#{i}") }
        warnings.times { |i| group.results << HealthReport::Result.warning("bar_#{i}", :very_bad, nil) }
        failures.times { |i| group.results << HealthReport::Result.failure("bar_#{i}", :very_bad, nil) }
      end
    end
  end
end
