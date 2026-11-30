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

RSpec.describe WorkPackages::ExportJob, "Integration" do
  let(:project) { create(:project) }
  let(:user) do
    create(:user,
           member_with_permissions: { project => %w[view_work_packages export_work_packages] })
  end
  let(:export) do
    create(:work_packages_export)
  end
  let(:query) { create(:query, name: "Query report 04/2021 äöü", project:) }
  let(:query_attributes) { {} }

  let(:job) { described_class.new(**jobs_args) }
  let(:jobs_args) do
    {
      export:,
      mime_type:,
      user:,
      options:,
      query:,
      query_attributes:
    }
  end
  let(:options) { {} }
  let(:mime_type) { :pdf }
  let(:test_time) { Time.zone.now }
  let(:test_time_s) { test_time.strftime("%Y-%m-%d_%H-%M") }

  let(:performed_job) do
    job.tap(&:perform_now)
  end

  subject(:job_status) do
    JobStatus::Status.find_by(job_id: job.job_id)
  end

  before do
    travel_to(test_time)
  end

  describe "paged CSV exports", with_settings: { work_packages_projects_export_limit: 2 } do
    let(:mime_type) { :csv }
    let(:query) do
      create(:global_query, user:, column_names: %i[id status], sort_criteria: [["id", "asc"]], group_by: "status")
    end

    [[0, 1], [2, 3], [4], []].each_with_index do |record_indices, index|
      it "writes the visible records for page #{index + 1} in query order" do
        records = create_list(:work_package, 5, project:)
        create(:work_package, project: create(:project, public: false))

        described_class.perform_now(**jobs_args, options: { page: index + 1 })

        file = export.attachments.sole.diskfile.path
        rows = CSV.read(file, headers: true, encoding: "bom|utf-8", col_sep: I18n.t(:general_csv_separator))
        expect(rows.by_col[0]).to eq(records.values_at(*record_indices).map { it.id.to_s })
      end
    end
  end

  describe "with special characters in the project title" do
    let(:project) { create(:project, name: "Foo Bla. Report No. 4/2021 with/for Case 42") }

    it "exports the job correctly, renaming the result" do
      expect { performed_job }.not_to raise_error

      expect(job_status.status).to eq "success"

      attachment = export.attachments.last
      expected = "Foo_Bla_Report_No._4_2021_with_for_Case_42_Query_report_04_2021_aou_#{test_time_s}.pdf"
      expect(attachment.filename).to eq expected
    end
  end

  describe "with overly long project title" do
    let(:project) { create(:project, name: "x" * 255) }

    it "exports the job correctly, limiting the result file length" do
      expect { performed_job }.not_to raise_error

      expect(job_status.status).to eq "success"

      attachment = export.attachments.last
      expect(attachment.filename.length).to eq 255
      expect(attachment.filename).to end_with "_#{test_time_s}.pdf"
    end
  end
end
