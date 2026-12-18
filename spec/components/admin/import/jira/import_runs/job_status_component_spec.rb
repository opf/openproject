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

RSpec.describe Admin::Import::Jira::ImportRuns::JobStatusComponent, type: :component do
  let(:job) { instance_double(GoodJob::Job, status:, active_job:) }
  let(:active_job) { instance_double(Import::JiraCreateProjectWorkPackagesJob, **job_attributes) }

  before { render_inline(described_class.new(job:)) }

  context "with a running job" do
    let(:status) { :running }
    let(:job_attributes) { { text: "Create Work Packages", progress: } }
    let(:progress) { { current: 113, total: 258, percentage: 43.8 } }

    it "shows the progress in the success color" do
      expect(page).to have_css(".Progress-item.color-bg-success-emphasis[style*='width: 43.8%']")
      expect(page).to have_no_css(".Progress-item.color-bg-danger-emphasis")
    end

    it "shows a progress counter" do
      counter = find_test_selector("job-counter")
      expect(counter).to have_text("(113/258)")
      expect(counter).to have_no_text("Stopped")
    end
  end

  context "with a succeeded job without progress" do
    let(:status) { :succeeded }
    let(:job_attributes) { { text: "Successful job" } }

    it "shows a full bar in the success color" do
      expect(page).to have_css(".Progress-item.color-bg-success-emphasis[style*='width: 100%']")
    end

    it "does not show a counter" do
      expect(page).to have_no_test_selector("job-counter")
    end
  end

  context "with a failed job" do
    let(:status) { :discarded }
    let(:job_attributes) { { text: "Create Work Packages", progress: } }
    let(:progress) { { current: 170, total: 174, percentage: 97.7 } }

    it "shows the progress reached before failing in the danger color" do
      expect(page).to have_css(".Progress-item.color-bg-danger-emphasis[style*='width: 97.7%']")
      expect(page).to have_no_css(".Progress-item.color-bg-success-emphasis")
    end

    it "shows where the job stopped" do
      counter = find_test_selector("job-counter")
      expect(counter).to have_text("(Stopped at 170/174)")
    end

    context "when it failed before processing its first item" do
      let(:progress) { { current: 0, total: 0, percentage: 0 } }

      it "shows no counter" do
        expect(page).to have_no_test_selector("job-counter")
      end

      it "shows an empty bar in the danger color" do
        expect(page).to have_css(".Progress-item.color-bg-danger-emphasis[style*='width: 0%']")
      end
    end
  end

  context "with a failed job without progress" do
    let(:status) { :discarded }
    let(:active_job) { instance_double(Import::JiraCreateTypesJob, text: "Create types") }

    it "shows a full bar in the danger color" do
      expect(page).to have_css(".Progress-item.color-bg-danger-emphasis[style*='width: 100%']")
      expect(page).to have_no_css(".Progress-item.color-bg-success-emphasis")
    end

    it "does not show a counter" do
      expect(page).to have_no_test_selector("job-counter")
    end
  end
end
