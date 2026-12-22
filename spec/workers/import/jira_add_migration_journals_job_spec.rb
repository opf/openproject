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

RSpec.describe Import::JiraAddMigrationJournalsJob do
  include_context "with a jira demo issue"

  before do
    set_up_project_for_work_packages
    create_work_packages
  end

  def add_migration_journals
    described_class.perform_now(jira_import.id, jira_project.id)
  end

  describe "#perform" do
    it "adds a migration journal to each work package" do
      work_package = WorkPackage.find("DPPP-6")
      journal_count_before = work_package.journals.count

      add_migration_journals

      work_package.reload
      expect(work_package.journals.count).to eq(journal_count_before + 1)
    end

    it "creates the journal with CausedByImport migrated cause" do
      add_migration_journals

      work_package = WorkPackage.find("DPPP-6")
      last_journal = work_package.journals.last

      expect(last_journal.cause).to eq({ "type" => "import", "migrated" => true })
    end

    it "preserves the original Jira updated_at timestamp on the work package" do
      jira_updated_at = Time.zone.parse(jira_issue_payload["fields"]["updated"])

      add_migration_journals

      work_package = WorkPackage.find("DPPP-6")
      expect(work_package.updated_at).to eq(jira_updated_at)
    end

    it "captures the current state including parent_id in the journal snapshot" do
      # First set parent (simulating what happens in Stage 9)
      parent_wp = WorkPackage.find("DPPP-6")
      child_wp = create(:work_package, project: parent_wp.project, type: parent_wp.type,
                                       status: parent_wp.status, priority: parent_wp.priority,
                                       origin_source: "jira_data_center", origin_host: jira.url,
                                       origin_id: "99999", origin_url: "#{jira.url}browse/DPPP-99")

      child_wp.update_column(:parent_id, parent_wp.id)

      add_migration_journals

      child_wp.reload
      last_journal = child_wp.journals.last
      expect(last_journal.data.parent_id).to eq(parent_wp.id)
    end

    context "when the import is aborting" do
      before do
        # rubocop:disable-next RSpec/AnyInstance
        allow_any_instance_of(Import::JiraImport)
          .to receive(:in_state?).with(:import_aborting).and_return(true)
      end

      it "stops iterating and reports the abortion" do
        expect { add_migration_journals }.to raise_error(Import::ProgressableJob::AbortionError)
      end
    end
  end

  describe "#progress" do
    subject(:job) { described_class.new(jira_import.id, jira_project.id) }

    context "when no cursor is set" do
      it "returns zeros" do
        expect(job.progress).to eq({ current: 0, total: 0, percentage: 0 })
      end
    end

    context "when there are work packages" do
      it "calculates progress based on cursor position" do
        work_package = WorkPackage.find("DPPP-6")
        jira_import.set_job_cursor(job, work_package.id)

        progress = job.progress
        expect(progress[:total]).to eq(1)
        expect(progress[:current]).to eq(1)
        expect(progress[:percentage]).to eq(100.0)
      end
    end
  end
end
