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

RSpec.describe HealthReports::SummaryComponent, type: :component do
  subject(:component) do
    described_class.new(report, report_href: "/health/report", run_checks_href: "/health/report/run")
  end

  let(:states) { %i[success success] }
  let(:report) do
    results = states.each_with_index.map do |state, index|
      HealthReport::Result.new(key: :"check_#{index}", state:, code: nil, context: nil)
    end

    HealthReport.new(results: [HealthReport::ResultGroup.new(key: :group, results:)],
                     created_at: Time.zone.local(2026, 12, 14, 10, 0))
  end

  before { render_inline(component) }

  it "summarizes a healthy report and links to it" do
    expect(page).to have_text("All checks passed")
    expect(page).to have_text("All connections and systems are working as expected. Last check:")
    expect(page).to have_link("Open full health report", href: "/health/report")
    expect(page).to have_no_button("Run checks now")
  end

  context "with failures and warnings" do
    let(:states) { %i[failure warning success] }

    it "reports the failures" do
      expect(page).to have_text("1 check failed")
      expect(page).to have_text("Some checks failed and the system does not work as expected.")
    end
  end

  context "with warnings only" do
    let(:states) { %i[warning warning success] }

    it "reports the warnings" do
      expect(page).to have_text("2 checks returned a warning")
      expect(page).to have_text("Some checks returned a warning.")
    end
  end

  context "without a report" do
    let(:report) { nil }

    it "offers to run the checks" do
      expect(page).to have_css("form[action='/health/report/run'][method='post']")
      expect(page).to have_button("Run checks now")
      expect(page).to have_no_link("Open full health report")
    end
  end
end
