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

# The import only produces valid data with semantic identifiers enabled: Jira project keys are
# uppercase, which Projects::Identifier rejects in classic mode.
RSpec.describe Import::JiraCreateProjectWorkPackagesJob, :webmock,
               with_settings: { work_packages_identifier: Setting::WorkPackageIdentifier::SEMANTIC } do
  include_context "with a jira demo issue"

  let(:resolution_date_cf) { create(:wp_custom_field, name: "Resolution Date (2)", field_format: "datetime") }
  let(:environment_cf) { create(:wp_custom_field, name: "Environment", field_format: "text") }
  let(:votes_cf) { create(:wp_custom_field, name: "Votes migrated from Jira", field_format: "int") }

  def stage_5_system_field_cfs
    jira_import.update!(system_field_custom_fields: { "resolutiondate" => resolution_date_cf.id,
                                                      "environment" => environment_cf.id,
                                                      "votes" => votes_cf.id })
  end

  describe "#perform" do
    context "when importing a full project with issues and comments" do
      before do
        create_project_role
        create_project
        stage_5_system_field_cfs
      end

      it "updates the project work package sequence counter to the highest imported sequence number" do
        create_work_packages

        expect(Project.find_by!(identifier: jira_project_key).wp_sequence_counter).to eq(6)
      end

      it "creates the work package with correct attributes" do
        create_work_packages

        work_package = WorkPackage.find("DPPP-6")
        expect(work_package.type.name).to eq("Bug")
        expect(work_package.start_date).to be_nil
        expect(work_package.due_date.to_s).to eq("2031-05-29")
        expect(work_package.estimated_hours).to eq(120.0)
        expect(work_package.remaining_hours).to eq(11.0)
        expect(work_package.status.name).to eq("In Progress")
        expect(work_package.status).not_to be_closed
        expect(work_package.priority.name).to eq("Highest")
        expect(work_package.author).to eq(op_user)
        expect(work_package.reporter).to eq(op_user)
        expect(work_package.assigned_to).to eq(op_user)
        expect(work_package.identifier).to eq("DPPP-6")
        expect(work_package.sequence_number).to eq(6)
        # we have both project-based aliases (DP and DPPP)
        # and aliases that come from issue being moved from one project to another (KIWNEU1)
        expect(work_package.semantic_aliases.pluck(:identifier).sort).to eq(["DP-6", "DPPP-1", "DPPP-6", "KIWNEU1-8"])
      end

      it "takes the work package timestamps from the jira issue" do
        create_work_packages

        work_package = WorkPackage.find("DPPP-6")
        expect(work_package.created_at).to eq(Time.zone.parse(jira_issue_payload["fields"]["created"]))
        expect(work_package.updated_at).to eq(Time.zone.parse(jira_issue_payload["fields"]["updated"]))
      end

      it "sets the origin fields for the imported work package" do
        create_work_packages

        work_package = WorkPackage.find("DPPP-6")
        expect(work_package.origin_source).to eq("jira_data_center")
        expect(work_package.origin_id).to eq(jira_issue.origin_id)
        expect(work_package.origin_host).to eq(jira.url)
        expect(work_package.origin_url).to eq("#{jira.url}/browse/DPPP-6")
      end

      # rubocop:disable Layout/LineLength
      # rubocop:disable-next RSpec/ExampleLength
      it "creates appropriate comments on the work package" do
        create_work_packages

        work_package = WorkPackage.find("DPPP-6")

        # 16 journals replay the Jira changelog and comments, enclosed by the creation and the migration entry
        expect(work_package.journals.count).to be 18
        expect(work_package.journals.where(notes: "Demo comment 1\n\n").count).to be 1
        expect(work_package.journals.where(notes: "Demo comment 2").count).to be 1
        expect(work_package.journals.where(notes: "Parampampam").count).to be 1
        cause1 = { "type" => "import",
                   "import_history" => [{
                     "items" => [{ "to" => "3", "from" => "10003", "field" => "status", "toString" => "In Progress", "fieldtype" => "jira",
                                   "fromString" => "To Do" }], "author_name" => "Pavel Balashou"
                   }] }
        expect(work_package.journals.where(cause: cause1).count).to be 1
        cause2 = { "type" => "import",
                   "import_history" => [{
                     "items" => [{ "to" => "10100", "from" => nil, "field" => "Attachment", "toString" => "airplane-wing-over-cloudy-sky.jpg",
                                   "fieldtype" => "jira", "fromString" => nil }], "author_name" => "Pavel Balashou"
                   }] }
        expect(work_package.journals.where(cause: cause2).count).to be 1
        notes1 = "## Environment\n<table><thead><tr><th>Field</th><th>Details</th></tr></thead>" \
                 "<tbody><tr><th>Environment</th><th>Production</th></tr>" \
                 "<tr><th>Browser</th><th>Chrome 120.0</th></tr>" \
                 "<tr><th>OS</th><th>Windows 11</th></tr>" \
                 "<tr><th>App Version</th><th>v3.2.1</th></tr></tbody></table>\n"
        expect(work_package.journals.where(notes: notes1).count).to be 1
        cause3 = { "type" => "import",
                   "import_history" => [{
                     "items" => [{ "to" => "1", "from" => "3", "field" => "priority", "toString" => "Highest", "fieldtype" => "jira",
                                   "fromString" => "Medium" }], "author_name" => "Pavel Balashou"
                   }] }
        expect(work_package.journals.where(cause: cause3).count).to be 1
        cause4 = { "type" => "import",
                   "import_history" => [{
                     "items" => [{ "to" => "10100", "from" => nil, "field" => "RemoteIssueLink",
                                   "toString" => "This issue links to \"123123123 (Web Link)\"", "fieldtype" => "jira", "fromString" => nil }], "author_name" => "Pavel Balashou"
                   }] }
        expect(work_package.journals.where(cause: cause4).count).to be 1
        cause5 = { "type" => "import",
                   "import_history" => [{
                     "items" => [{ "to" => nil, "from" => nil, "field" => "description",
                                   "toString" => "#  \n# Demo Issue\n## Summary\n\n\nThis is a demonstration issue created to showcase the structure and formatting of a typical Jira ticket using wiki markup.\n## Description\n\n\nThis issue serves as a **template** and *reference example* for how to write well-structured Jira descriptions.\n## Steps to Reproduce\n1. Navigate to the application homepage\n1. Log in with valid credentials\n1. Click on the **Settings** icon in the top-right corner\n1. Select *Account Preferences* from the dropdown menu\n1. Observe the unexpected behavior\n\n\n## Expected Behavior\n\n\nThe application should display the account preferences page with all user settings loaded correctly.\n## Actual Behavior\n\n\nThe page fails to load and displays the following error:\n```java\nError 500: Internal Server Error\nFailed to retrieve user preferences. Please try again later.\n```\n## Environment\n<table><thead><tr><th>Field</th><th>Details</th></tr></thead><tbody><tr><th>Environment</th><th>Production</th></tr><tr><th>Browser</th><th>Chrome 120.0</th></tr><tr><th>OS</th><th>Windows 11</th></tr><tr><th>App Version</th><th>v3.2.1</th></tr></tbody></table>\n\n## Attachments / Notes\n- Screenshot of the error has been attached\n- Issue occurs **consistently** — reproduced 5/5 times\n- Related to ticket: [DEMO-101]\n\n\n## Priority & Impact\n\n\n**High Priority** — Affects all users attempting to access account settings.", "fieldtype" => "jira", "fromString" => "# Demo Issue\n\n\n## Summary\nThis is a demonstration issue created to showcase the structure and formatting of a typical Jira ticket using wiki markup.\n\n\n## Description\nThis issue serves as a **template** and *reference example* for how to write well-structured Jira descriptions.\n\n\n## Steps to Reproduce\n1. Navigate to the application homepage\n1. Log in with valid credentials\n1. Click on the **Settings** icon in the top-right corner\n1. Select *Account Preferences* from the dropdown menu\n1. Observe the unexpected behavior\n\n\n## Expected Behavior\nThe application should display the account preferences page with all user settings loaded correctly.\n\n\n## Actual Behavior\nThe page fails to load and displays the following error:\n```\nError 500: Internal Server Error\nFailed to retrieve user preferences. Please try again later.\n```\n\n\n## Environment\n<table><thead><tr><th>Field</th><th>Details</th></tr></thead><tbody><tr><th>Environment</th><th>Production</th></tr><tr><th>Browser</th><th>Chrome 120.0</th></tr><tr><th>OS</th><th>Windows 11</th></tr><tr><th>App Version</th><th>v3.2.1</th></tr></tbody></table>\n\n\n\n## Attachments / Notes\n- Screenshot of the error has been attached\n- Issue occurs **consistently** — reproduced 5/5 times\n- Related to ticket: [DEMO-101]\n\n\n## Priority & Impact\n**High Priority** — Affects all users attempting to access account settings." }], "author_name" => "Dominic Bräunlein"
                   }] }
        expect(work_package.journals.where(cause: cause5).count).to be 1
      end
      # rubocop:enable Layout/LineLength

      it "creates references for imported entities" do
        expect { create_work_packages }
          .to change(Import::JiraOpenProjectReference, :count).by_at_least(4)
      end

      it "closes the activity with a migration entry" do
        create_work_packages

        journal = WorkPackage.find("DPPP-6").journals.order(:version).last
        expect(journal.cause).to eq("type" => "import", "migrated" => true)
        expect(journal.created_at).to be_within(1.minute).of(Time.current)
      end

      describe "attachments" do
        let(:work_package) { WorkPackage.find("DPPP-6") }
        let(:attachment) { work_package.attachments.sole }
        let(:jira_attachment_payload) { jira_issue_payload["fields"]["attachment"].sole }

        it "prepares the attachment from the Jira metadata" do
          create_work_packages

          expect(attachment).to have_attributes(
            status: "import_prepared",
            filename: "airplane-wing-over-cloudy-sky.jpg",
            filesize: 136426,
            content_type: "image/jpeg",
            author: op_user
          )
        end

        it "takes the attachment timestamps from the date it was attached in Jira" do
          create_work_packages

          attached_at = Time.zone.parse(jira_attachment_payload["created"])
          expect(attachment).to have_attributes(created_at: attached_at, updated_at: attached_at)
        end

        it "keeps the Jira attachment for downloading the file" do
          create_work_packages

          jira_attachment = Import::JiraAttachment.sole
          expect(jira_attachment).to have_attributes(
            origin_id: "10100",
            jira_issue:,
            jira_project:,
            payload: jira_attachment_payload
          )
          expect(jira_import.find_op_leg(jira_attachment)).to eq(attachment)
        end

        it "records the attachment in every journal" do
          create_work_packages

          attachment_ids_by_journal = work_package.journals.map { |journal| journal.attachable_journals.pluck(:attachment_id) }
          expect(attachment_ids_by_journal).to all(eq([attachment.id]))
        end

        context "with an attachment missing the date it was attached" do
          let(:jira_issue_payload) do
            super().tap do |payload|
              attachments = payload["fields"]["attachment"]
              attachments << attachments.sole.merge("id" => "10101", "filename" => "undated.jpg").except("created")
            end
          end
          let(:undated_attachment) { work_package.attachments.find_by!(filename: "undated.jpg") }

          it "dates it at the time of the import" do
            create_work_packages

            expect(undated_attachment.created_at).to be_within(1.minute).of(Time.current)
          end
        end

        context "with an uploader not otherwise involved in the issue" do
          let(:uploader) { create(:user) }
          let(:jira_issue_payload) do
            super().tap do |payload|
              payload["fields"]["attachment"].sole["author"]["key"] = "JIRAUSER10001"
            end
          end

          before do
            jira_uploader = create(:jira_user, jira_import:, origin_id: "JIRAUSER10001")
            create(:jira_open_project_reference,
                   jira_import:,
                   jira_entity_class: "Import::JiraUser",
                   jira_entity_id: jira_uploader.id.to_s,
                   op_entity_class: "User",
                   op_entity_id: uploader.id.to_s)
          end

          it "adds the uploader as a project member" do
            create_work_packages

            expect(Project.find_by!(identifier: jira_project_key).users).to include(uploader)
          end
        end

        context "when the attachment is embedded as an image" do
          let(:jira_issue_payload) do
            super().tap do |payload|
              payload["fields"]["description"] = "The wing: !airplane-wing-over-cloudy-sky.jpg!"
              payload["fields"]["comment"]["comments"].first["body"] = "Again: !airplane-wing-over-cloudy-sky.jpg!"
            end
          end
          let(:image) { "![](/api/v3/attachments/#{attachment.id}/content)" }

          it "links the description to the attachment" do
            create_work_packages

            expect(work_package.description).to eq("The wing: #{image}")
          end

          it "links the comment to the attachment" do
            create_work_packages

            expect(work_package.journals.where(notes: "Again: #{image}")).to exist
          end

          context "with an older attachment of the same name" do
            let(:jira_issue_payload) do
              super().tap do |payload|
                attachments = payload["fields"]["attachment"]
                attachments << attachments.sole.merge("id" => "10099", "created" => "2026-03-17T08:00:00.000+0000")
              end
            end
            let(:attachment) do
              newer_jira_attachment = Import::JiraAttachment.find_by!(origin_id: "10100")
              jira_import.find_op_leg(newer_jira_attachment)
            end

            it "links the most recent one" do
              create_work_packages

              expect(work_package.description).to eq("The wing: #{image}")
            end
          end
        end
      end

      context "when another issue of the import shares the type, status and priority" do
        before do
          create(:jira_issue,
                 jira_import:,
                 origin_id: "10406",
                 jira_project:,
                 payload: jira_issue_payload.deep_dup.merge("id" => "10406", "key" => "#{jira_project_key}-1124"))
        end

        it "keeps them marked as created by the import" do
          create_work_packages

          references = Import::JiraOpenProjectReference.where(jira_import:, op_entity_class: %w[Type Status IssuePriority])
          expect(references.pluck(:op_entity_class, :uses_existing))
            .to contain_exactly(["Type", false], ["Status", false], ["IssuePriority", false])
        end

        it "writes the type's workflow only for the first issue" do
          allow(OpenProject::Mutex).to receive(:with_advisory_lock_transaction).and_call_original

          create_work_packages

          expect(OpenProject::Mutex).to have_received(:with_advisory_lock_transaction)
            .with(an_instance_of(Workflow)).once
        end
      end

      context "when finding or creating a status" do
        it "takes a transaction scoped lock when creating a status" do
          allow(OpenProject::Mutex).to receive(:with_advisory_lock).and_call_original
          expect { create_work_packages }.to change(Status, :count).by(1)
          expect(OpenProject::Mutex).to have_received(:with_advisory_lock)
            .with(Status, "jira_import_create_status_in_progress", transaction: true)
            .once
        end

        it "does not lock when the status already exists" do
          create(:status, name: "IN PROGRESS")
          allow(OpenProject::Mutex).to receive(:with_advisory_lock).and_call_original

          expect { create_work_packages }.to not_change(Status, :count)
          expect(OpenProject::Mutex).not_to have_received(:with_advisory_lock).with(Status, any_args)
        end

        context "when another job creates the status while this one waits for the lock" do
          before { as_concurrent_job(Status) { create(:status, name: "In Progress") } }

          it "uses the status the other job created" do
            expect { with_query_cache { create_work_packages } }.to change(Status, :count).by(1)
            expect(WorkPackage.last.status.name).to eq("In Progress")
          end
        end
      end

      context "when another job adds the status to the type's workflow first" do
        let(:project) { Project.find_by!(identifier: jira_project_key) }
        let(:type) { create(:type, name: "Bug") }
        let(:workflow) { create(:named_workflow) }
        let!(:status) { create(:status, name: "In Progress") }
        let(:variant) { create(:project_owned_type_variant, project:, type:, workflow:) }

        before { create(:project_type, project:, type:, variant:) }

        def add_status
          create(:status_transition, type_variant: variant, role: Role.find_by!(name: "JiraMember"), old_status: status,
                                     new_status: status)
        end

        def transitions
          workflow.status_transitions.pluck(:role_id, :old_status_id, :new_status_id)
        end

        it "keeps the issue's status and leaves the workflow unchanged" do
          transitions_from_other_job = nil
          as_concurrent_job(Workflow) do
            add_status
            transitions_from_other_job = transitions
          end

          with_query_cache { create_work_packages }

          expect(WorkPackage.last.status.name).to eq("In Progress")
          expect(transitions).to eq(transitions_from_other_job)
        end
      end

      context "when finding or creating a type" do
        it "takes a transaction scoped lock when creating a type" do
          allow(OpenProject::Mutex).to receive(:with_advisory_lock).and_call_original
          expect { create_work_packages }.to change(Type, :count).by(1)
          expect(OpenProject::Mutex).to have_received(:with_advisory_lock)
            .with(Type, "jira_import_create_type_bug", transaction: true)
            .once
        end

        it "does not lock when the type already exists" do
          create(:type, name: "BUG")
          allow(OpenProject::Mutex).to receive(:with_advisory_lock).and_call_original

          expect { create_work_packages }.to not_change(Type, :count)
          expect(OpenProject::Mutex).not_to have_received(:with_advisory_lock).with(Type, any_args)
        end
      end

      context "when finding or creating a priority" do
        it "takes a transaction scoped lock when creating a priority" do
          allow(OpenProject::Mutex).to receive(:with_advisory_lock).and_call_original
          expect { create_work_packages }.to change(IssuePriority, :count).by(1)
          expect(OpenProject::Mutex).to have_received(:with_advisory_lock)
            .with(IssuePriority, "jira_import_create_issue_priority_highest", transaction: true)
            .once
        end

        it "does not lock when the priority already exists" do
          create(:issue_priority, name: "HIGHEST")
          allow(OpenProject::Mutex).to receive(:with_advisory_lock).and_call_original

          expect { create_work_packages }.to not_change(IssuePriority, :count)
          expect(OpenProject::Mutex).not_to have_received(:with_advisory_lock).with(IssuePriority, any_args)
        end
      end

      context "when the issue carries no updated timestamp" do
        let(:jira_issue_payload) { super().tap { |payload| payload["fields"].delete("updated") } }

        it "still replays the changelog and the comments" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.journals.count).to be 18
          expect(work_package.journals.where(notes: "Demo comment 2").count).to be 1
        end
      end

      context "when Jira status category is 'indeterminate'" do
        let(:jira_issue_payload) do
          super().tap { |payload| payload["fields"]["status"]["statusCategory"]["key"] = "indeterminate" }
        end

        it "creates status with in_progress category" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.status.category).to eq("in_progress")
        end
      end

      context "when Jira status category is 'new'" do
        let(:jira_issue_payload) do
          super().tap { |payload| payload["fields"]["status"]["statusCategory"]["key"] = "new" }
        end

        it "creates status with to_do category" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.status.category).to eq("to_do")
        end
      end

      context "when Jira status category is 'done'" do
        let(:jira_issue_payload) do
          super().tap { |payload| payload["fields"]["status"]["statusCategory"]["key"] = "done" }
        end

        it "creates status with closed category" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.status.category).to eq("closed")
          expect(work_package.status).to be_closed
        end
      end

      context "when Jira status category is 'undefined'" do
        let(:jira_issue_payload) do
          super().tap { |payload| payload["fields"]["status"]["statusCategory"]["key"] = "undefined" }
        end

        it "creates status with nil category" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.status.category).to be_nil
        end
      end

      context "with new work package start date defaulting to add date",
              with_settings: { work_package_startdate_is_adddate: true } do
        it "still imports the issue without a start date" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.start_date).to be_nil
        end
      end

      context "when importing the due date" do
        before { week_with_saturday_and_sunday_as_weekend }

        context "when it falls on a working day" do
          it "keeps the work package scheduled on working days only" do
            create_work_packages

            expect(WorkPackage.find("DPPP-6"))
              .to have_attributes(due_date: Date.new(2031, 5, 29), ignore_non_working_days: false)
          end
        end

        context "when it falls on a weekend" do
          let(:jira_issue_payload) { super().deep_merge("fields" => { "duedate" => "2031-05-31" }) }

          it "keeps the due date by including non-working days" do
            create_work_packages

            expect(WorkPackage.find("DPPP-6"))
              .to have_attributes(due_date: Date.new(2031, 5, 31), ignore_non_working_days: true)
          end
        end

        context "when it falls on a non-working day of the instance" do
          before { create(:non_working_day, date: Date.new(2031, 5, 29)) }

          it "keeps the due date by including non-working days" do
            create_work_packages

            expect(WorkPackage.find("DPPP-6"))
              .to have_attributes(due_date: Date.new(2031, 5, 29), ignore_non_working_days: true)
          end
        end

        context "when the issue has none" do
          let(:jira_issue_payload) { super().deep_merge("fields" => { "duedate" => nil }) }

          it "keeps the work package scheduled on working days only" do
            create_work_packages

            expect(WorkPackage.find("DPPP-6"))
              .to have_attributes(due_date: nil, ignore_non_working_days: false)
          end
        end
      end

      context "if priority is nil or hidden in jira filed configuration" do
        let(:jira_issue_payload) do
          JSON.parse(Rails.root.join("spec/fixtures/import/jira/issue_without_priority.json").read)
        end

        it "creates work package with default priority if it exists" do
          priority = create(:default_priority)
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.priority).to eq(priority)
        end

        it "raises an error if default priority does not exist" do
          expect { create_work_packages }
            .to raise_error("Create a priority. OpenProject work package requires a priority!")
        end
      end

      context "when there is issue from a different import run with the same jira_project_id" do
        let(:other_jira_import) do
          create(:jira_import,
                 jira:,
                 author:,
                 projects: [{ "id" => jira_project_id, "key" => jira_project_key, "name" => jira_project_name }])
        end

        let(:other_issue_payload) do
          jira_issue_payload.deep_dup.tap do |payload|
            payload["id"] = "99999"
            payload["key"] = "#{jira_project_key}-1123"
            payload["fields"]["summary"] = "ISSUE 1123"
          end
        end

        let!(:other_jira_issue) do
          create(:jira_issue,
                 jira_import: other_jira_import,
                 origin_id: "99999",
                 jira_project:,
                 payload: other_issue_payload)
        end

        it "only imports issues fetched in the current import run" do
          create_work_packages

          expect(WorkPackage.find("DPPP-6")).to be_present
          expect { WorkPackage.find("DPPP-1123") }.to raise_error(ActiveRecord::RecordNotFound)
          expect(WorkPackage.count).to eq(1)
        end
      end

      context "when the import is aborting" do
        before do
          # rubocop:disable-next RSpec/AnyInstance
          allow_any_instance_of(Import::JiraImport)
            .to receive(:in_state?).with(:import_aborting).and_return(true)
        end

        it "reports the abortion and still updates the project work package sequence counter" do
          expect { create_work_packages }.to raise_error(Import::ProgressableJob::AbortionError)

          expect(Project.find_by!(identifier: jira_project_key).wp_sequence_counter).to eq(6)
        end
      end

      context "when a referenced jira user is not found in the import data" do
        before do
          jira_user.destroy!
          jira_user_reference.destroy!
          allow(Rails.logger).to receive(:warn)
        end

        it "uses DeletedUser as a fallback for author, assignee and reporter" do
          create_work_packages
          deleted_user = DeletedUser.first

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.author).to eq(deleted_user)
          expect(work_package.reporter).to eq(deleted_user)
          expect(work_package.assigned_to).to eq(deleted_user)
        end

        it "logs a warning about the missing user" do
          create_work_packages

          expect(Rails.logger).to have_received(:warn).with(
            /Import::JiraUser with jira_user_key JIRAUSER10000 not found! Using DeletedUser instead\./
          ).at_least(:once)
        end

        it "adds no project member for the deleted user" do
          create_work_packages

          expect(Project.find_by!(identifier: jira_project_key).users).to be_empty
        end
      end

      context "when jira provides no author for a comment" do
        let(:jira_issue_payload) do
          super().tap { |payload| payload["fields"]["comment"]["comments"].first.delete("author") }
        end

        it "attributes the comment to the system user" do
          create_work_packages

          journal = WorkPackage.find("DPPP-6").journals.find_by(notes: "Demo comment 1\n\n")
          expect(journal.user).to eq(User.system)
        end

        it "adds no project member for the comment" do
          create_work_packages

          expect(Project.find_by!(identifier: jira_project_key).users).to contain_exactly(op_user)
        end
      end

      context "when jira provides no author for an attachment" do
        let(:jira_issue_payload) do
          super().tap { |payload| payload["fields"]["attachment"].sole.delete("author") }
        end

        it "attributes the attachment to the system user" do
          create_work_packages

          expect(WorkPackage.find("DPPP-6").attachments.sole.author).to eq(User.system)
        end
      end

      context "with version assignments" do
        let(:op_project) { Project.find_by!(identifier: jira_project_key) }

        let!(:jira_fix_version) do
          create(:jira_version,
                 jira_import:,
                 jira_project:,
                 origin_id: "10001",
                 payload: { "id" => "10001", "name" => "v1.0" })
        end

        let!(:jira_affected_version) do
          create(:jira_version,
                 jira_import:,
                 jira_project:,
                 origin_id: "10002",
                 payload: { "id" => "10002", "name" => "v0.9" })
        end

        let!(:target_version) { create(:version, name: "v1.0", project: op_project) }
        let!(:observed_in_version) { create(:version, name: "v0.9", project: op_project) }

        let(:jira_issue_payload) do
          super().deep_merge(
            "fields" => {
              "fixVersions" => [{ "id" => "10001", "name" => "v1.0" }],
              "versions" => [{ "id" => "10002", "name" => "v0.9" }]
            }
          )
        end

        before do
          create(:jira_open_project_reference,
                 jira_import:,
                 jira_entity_class: jira_fix_version.class.to_s,
                 jira_entity_id: jira_fix_version.id.to_s,
                 op_entity_class: target_version.class.to_s,
                 op_entity_id: target_version.id.to_s)

          create(:jira_open_project_reference,
                 jira_import:,
                 jira_entity_class: jira_affected_version.class.to_s,
                 jira_entity_id: jira_affected_version.id.to_s,
                 op_entity_class: observed_in_version.class.to_s,
                 op_entity_id: observed_in_version.id.to_s)
        end

        it "assigns target versions from fixVersions" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.target_versions).to include(target_version)
        end

        it "assigns observed_in versions from versions" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.observed_in_versions).to include(observed_in_version)
        end
      end

      context "when fixVersions and versions are empty" do
        let(:jira_issue_payload) do
          super().deep_merge("fields" => { "fixVersions" => [], "versions" => [] })
        end

        it "creates work package without versions" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.target_versions).to be_empty
          expect(work_package.observed_in_versions).to be_empty
        end
      end

      context "when version reference is not found" do
        let!(:jira_fix_version) do
          create(:jira_version,
                 jira_import:,
                 jira_project:,
                 origin_id: "10001",
                 payload: { "id" => "10001", "name" => "v1.0" })
        end

        let(:jira_issue_payload) do
          super().deep_merge(
            "fields" => {
              "fixVersions" => [{ "id" => "10001", "name" => "v1.0" }],
              "versions" => []
            }
          )
        end

        it "creates work package without that version when no reference exists" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.target_versions).to be_empty
        end
      end

      context "with sprint assignments" do
        let(:op_project) { Project.find_by!(identifier: jira_project_key) }
        let(:sprint_value) { [] }
        let(:jira_issue_payload) { super().deep_merge("fields" => { "customfield_10102" => sprint_value }) }
        let(:work_package) { WorkPackage.find("DPPP-6") }

        def stage_sprint(origin_id, sprint)
          jira_sprint = create(:jira_sprint, jira_import:, origin_id:)
          create(:jira_open_project_reference,
                 jira_import:,
                 jira_entity_class: jira_sprint.class.to_s,
                 jira_entity_id: jira_sprint.id.to_s,
                 op_entity_class: sprint.class.to_s,
                 op_entity_id: sprint.id.to_s)
          sprint
        end

        def closed(id) = { "id" => id, "state" => "closed", "completeDate" => "2026-01-04T22:03:28.766Z" }

        before do
          create(:jira_field,
                 jira_import:,
                 origin_id: "customfield_10102",
                 payload: { "id" => "customfield_10102",
                            "schema" => { "type" => "array", "items" => "string",
                                          "custom" => "com.pyxis.greenhopper.jira:gh-sprint" } })
        end

        context "when the issue was carried over into an open sprint" do
          let(:sprint_value) { [{ "id" => 2, "state" => "active" }, closed(1)] }

          it "assigns the open sprint" do
            stage_sprint("1", create(:sprint, :completed, project: op_project))
            open_sprint = stage_sprint("2", create(:sprint, :active, project: op_project))

            create_work_packages

            expect(work_package.sprint).to eq(open_sprint)
          end
        end

        context "when every sprint of the issue is closed" do
          let(:sprint_value) { [closed(1)] }

          it "assigns the completed sprint" do
            completed_sprint = stage_sprint("1", create(:sprint, :completed, project: op_project))

            create_work_packages

            expect(work_package.sprint).to eq(completed_sprint)
          end
        end

        context "when several issues are in the same sprint" do
          let(:sprint_value) { [closed(1)] }

          before do
            create(:jira_issue,
                   jira_import:,
                   origin_id: "10406",
                   jira_project:,
                   payload: jira_issue_payload.deep_dup.merge("id" => "10406", "key" => "#{jira_project_key}-1124"))
          end

          it "assigns all of them and looks the sprint up once" do
            sprint = stage_sprint("1", create(:sprint, :completed, project: op_project))
            allow(Import::JiraSprint).to receive(:find_by).and_call_original

            create_work_packages

            expect(WorkPackage.where(project: op_project).map(&:sprint)).to eq([sprint, sprint])
            expect(Import::JiraSprint).to have_received(:find_by).once
          end
        end

        context "when the sprint is owned by another project" do
          let(:sprint_value) { [{ "id" => 3, "state" => "future" }] }

          it "assigns the sprint" do
            foreign_sprint = stage_sprint("3", create(:sprint, project: create(:project)))

            create_work_packages

            expect(work_package.sprint).to eq(foreign_sprint)
          end
        end

        context "when the project owns an active sprint and receives another one" do
          let(:sprint_value) { [{ "id" => 3, "state" => "active" }] }

          before do
            create(:sprint, :active, project: op_project)
            stage_sprint("3", create(:sprint, :active, project: create(:project)))
          end

          it "allows multiple active sprints in the project" do
            create_work_packages

            expect(op_project.reload).to be_allow_multiple_active_sprints
          end
        end

        context "when the project only receives an active sprint" do
          let(:sprint_value) { [{ "id" => 3, "state" => "active" }] }

          it "leaves the setting alone" do
            stage_sprint("3", create(:sprint, :active, project: create(:project)))

            create_work_packages

            expect(op_project.reload).not_to be_allow_multiple_active_sprints
          end
        end

        context "when the sprint was not imported" do
          let(:sprint_value) { [{ "id" => 9, "state" => "active" }] }

          it "creates the work package without a sprint" do
            create_work_packages

            expect(work_package.sprint).to be_nil
          end
        end
      end

      context "with labels" do
        let(:jira_issue_payload) do
          super().tap { |payload| payload["fields"]["labels"] = %w[backend urgent] }
        end

        it "attaches the jira labels to the work package" do
          create_labels
          create_work_packages

          expect(WorkPackage.find("DPPP-6").labels.pluck(:name)).to contain_exactly("backend", "urgent")
        end

        it "records the labels in the work package journal" do
          create_labels
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.journals.last.label_journals.pluck(:label_id)).to match_array(work_package.label_ids)
        end

        context "when a label with the same name already exists in a different case" do
          let!(:existing_label) { create(:label, name: "Backend") }

          it "attaches the existing label instead of a second one" do
            create_labels
            create_work_packages

            expect(WorkPackage.find("DPPP-6").labels).to include(existing_label)
            expect(Label.named("backend").count).to eq(1)
          end
        end

        context "when a second issue carries the same label" do
          let!(:jira_issue2) do
            payload = jira_issue_payload.deep_dup
            payload["id"] = "10406"
            payload["key"] = "DPPP-7"
            payload["fields"]["labels"] = %w[backend]
            create(:jira_issue, jira_import:, origin_id: "10406", jira_project:, payload:)
          end

          it "attaches the one label to both work packages" do
            create_labels
            create_work_packages

            expect(WorkPackage.find("DPPP-7").labels.pluck(:name)).to eq(["backend"])
            expect(WorkPackage.find("DPPP-6").labels).to include(Label.named("backend").first)
          end
        end

        context "when the issue has no labels" do
          let(:jira_issue_payload) { super().tap { |payload| payload["fields"]["labels"] = [] } }

          it "leaves the work package without labels" do
            create_labels
            create_work_packages

            expect(WorkPackage.find("DPPP-6").labels).to be_empty
          end
        end

        context "when the labels field is hidden in the jira field configuration" do
          let(:jira_issue_payload) { super().tap { |payload| payload["fields"].delete("labels") } }

          it "imports the work package without labels" do
            create_labels
            create_work_packages

            expect(WorkPackage.find("DPPP-6").labels).to be_empty
          end
        end

        context "when the labels field is not an array" do
          let(:jira_issue_payload) do
            super().tap { |payload| payload["fields"]["labels"] = "backend" }
          end

          it "imports the work package without labels and does not log a missing one" do
            allow(Rails.logger).to receive(:warn)

            create_labels
            create_work_packages

            expect(WorkPackage.find("DPPP-6").labels).to be_empty
            expect(Rails.logger).not_to have_received(:warn).with(/backend/)
          end
        end

        context "when the labels stage did not run" do
          it "imports the work package without labels and logs them" do
            allow(Rails.logger).to receive(:warn)

            create_work_packages

            expect(WorkPackage.find("DPPP-6").labels).to be_empty
            expect(Rails.logger).to have_received(:warn).with(/backend, urgent/)
          end
        end
      end

      context "with category assignments" do
        let(:op_project) { Project.find_by!(identifier: jira_project_key) }

        let!(:jira_component_backend) do
          create(:jira_component,
                 jira_import:,
                 jira_project:,
                 origin_id: "10100",
                 payload: { "id" => "10100", "name" => "Backend" })
        end

        let!(:jira_component_frontend) do
          create(:jira_component,
                 jira_import:,
                 jira_project:,
                 origin_id: "10101",
                 payload: { "id" => "10101", "name" => "Frontend" })
        end

        let!(:backend_category) { create(:category, name: "Backend", project: op_project) }
        let!(:frontend_category) { create(:category, name: "Frontend", project: op_project) }

        let(:jira_issue_payload) do
          super().deep_merge(
            "fields" => {
              "components" => [
                { "id" => "10100", "name" => "Backend" },
                { "id" => "10101", "name" => "Frontend" }
              ]
            }
          )
        end

        before do
          create(:jira_open_project_reference,
                 jira_import:,
                 jira_entity_class: jira_component_backend.class.to_s,
                 jira_entity_id: jira_component_backend.id.to_s,
                 op_entity_class: backend_category.class.to_s,
                 op_entity_id: backend_category.id.to_s)

          create(:jira_open_project_reference,
                 jira_import:,
                 jira_entity_class: jira_component_frontend.class.to_s,
                 jira_entity_id: jira_component_frontend.id.to_s,
                 op_entity_class: frontend_category.class.to_s,
                 op_entity_id: frontend_category.id.to_s)
        end

        it "assigns categories from components" do
          create_work_packages

          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.categories).to contain_exactly(backend_category, frontend_category)
        end

        context "when issue has a single component" do
          let(:jira_issue_payload) do
            super().deep_merge(
              "fields" => {
                "components" => [{ "id" => "10100", "name" => "Backend" }]
              }
            )
          end

          it "assigns a single category" do
            create_work_packages

            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.categories).to contain_exactly(backend_category)
          end
        end

        context "when components array is empty" do
          let(:jira_issue_payload) do
            super().deep_merge("fields" => { "components" => [] })
          end

          it "creates work package without categories" do
            create_work_packages

            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.categories).to be_empty
          end
        end

        context "when components field is nil" do
          let(:jira_issue_payload) do
            super().deep_merge("fields" => { "components" => nil })
          end

          it "creates work package without categories" do
            create_work_packages

            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.categories).to be_empty
          end
        end

        context "when component reference is not found" do
          before do
            Import::JiraOpenProjectReference.where(
              jira_entity_class: jira_component_frontend.class.to_s,
              jira_entity_id: jira_component_frontend.id.to_s
            ).destroy_all
          end

          it "assigns only the categories that have references" do
            create_work_packages

            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.categories).to contain_exactly(backend_category)
          end
        end

        context "when a second issue carries the same component" do
          let!(:jira_issue2) do
            payload = jira_issue_payload.deep_dup
            payload["id"] = "10406"
            payload["key"] = "DPPP-7"
            payload["fields"]["components"] = [{ "id" => "10100", "name" => "Backend" }]
            create(:jira_issue, jira_import:, origin_id: "10406", jira_project:, payload:)
          end

          it "assigns the same category to both work packages" do
            create_work_packages

            expect(WorkPackage.find("DPPP-6").categories).to include(backend_category)
            expect(WorkPackage.find("DPPP-7").categories).to contain_exactly(backend_category)
          end
        end
      end

      context "with resolution fields" do
        context "when an issue's resolution is set" do
          let(:jira_issue_payload) do
            super().tap do |payload|
              payload["fields"]["status"]["name"] = "Done"
              payload["fields"]["resolution"] = { "name" => "Fixed" }
            end
          end

          it "appends the resolution value to the status" do
            expect { create_work_packages }.to change(Status, :count).by(1)
            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.status.name).to eq("Done - Fixed")
          end

          it "does not add a resolution date field when no issue has the field set" do
            create_work_packages
            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.type_variant.custom_field_ids).not_to include(resolution_date_cf.id)
          end

          context "when the status with resolution already exists" do
            let!(:existing_status) { create(:status, name: "Done - Fixed") }

            it "does not create a new status" do
              expect { create_work_packages }.not_to change(Status, :count)

              work_package = WorkPackage.find("DPPP-6")
              expect(work_package.status.name).to eq("Done - Fixed")
            end
          end

          context "when the import is configured to exclude resolution fields" do
            let(:jira) { create(:jira, exclude_resolution_fields: true) }

            it "ignores the resolution for the status" do
              expect { create_work_packages }.to change(Status, :count).by(1)
              work_package = WorkPackage.find("DPPP-6")
              expect(work_package.status.name).to eq("Done")
            end
          end
        end

        context "when an issue's resolutiondate is set" do
          let(:jira_issue_payload) do
            super().tap do |payload|
              payload["fields"]["resolutiondate"] = "2026-09-12T12:18:05.851+0000"
            end
          end

          it "stores the resolutiondate in a datetime custom field" do
            create_work_packages
            work_package = WorkPackage.find("DPPP-6")
            resolution_date = work_package.send(resolution_date_cf.attribute_getter)
            expect(resolution_date).to eq(Time.utc(2026, 9, 12, 12, 18, 5))
          end

          context "when only some issues have a resolutiondate" do
            let!(:jira_issue2) do
              payload = jira_issue_payload.deep_dup
              payload["id"] = "10406"
              payload["key"] = "DPPP-7"
              payload["fields"]["resolutiondate"] = nil
              create(:jira_issue, jira_import:, origin_id: "10406", jira_project:, payload:)
            end

            it "adds the Resolution Date field to all work packages' type" do
              create_work_packages

              wp_with_date = WorkPackage.find("DPPP-6")
              wp_without_date = WorkPackage.find("DPPP-7")

              expect(wp_without_date.type_variant.custom_field_ids).to include(resolution_date_cf.id)
              expect(wp_without_date.send(resolution_date_cf.attribute_getter)).to be_nil
              expect(wp_with_date.send(resolution_date_cf.attribute_getter)).to eq(Time.utc(2026, 9, 12, 12, 18, 5))
            end
          end

          context "when the custom field from stage 5 is missing" do
            before { jira_import.update!(system_field_custom_fields: {}) }

            it "ignores the resolution date field" do
              create_work_packages
              work_package = WorkPackage.find("DPPP-6")
              expect(work_package.type_variant.custom_field_ids).not_to include(resolution_date_cf.id)
            end
          end

          context "when the import is configured to exclude resolution fields" do
            let(:jira) { create(:jira, exclude_resolution_fields: true) }

            it "ignores the field" do
              create_work_packages
              work_package = WorkPackage.find("DPPP-6")
              expect(work_package.type_variant.custom_field_ids).not_to include(resolution_date_cf.id)
            end
          end
        end
      end

      context "with the environment field" do
        context "when an issue's environment is set" do
          let(:jira_issue_payload) do
            super().tap do |payload|
              payload["fields"]["environment"] = "*Browser:* Firefox 140\n\nh2. Server\n\nStaging"
            end
          end

          it "stores the converted environment in a text custom field" do
            create_work_packages
            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.send(environment_cf.attribute_getter))
              .to eq("**Browser:** Firefox 140\n\n\n## Server\n\n\nStaging")
          end

          context "when only some issues have an environment" do
            let!(:jira_issue2) do
              payload = jira_issue_payload.deep_dup
              payload["id"] = "10406"
              payload["key"] = "DPPP-7"
              payload["fields"]["environment"] = nil
              create(:jira_issue, jira_import:, origin_id: "10406", jira_project:, payload:)
            end

            it "adds the Environment field to all work packages' type" do
              create_work_packages

              wp_with_environment = WorkPackage.find("DPPP-6")
              wp_without_environment = WorkPackage.find("DPPP-7")

              expect(wp_without_environment.type_variant.custom_field_ids).to include(environment_cf.id)
              expect(wp_without_environment.send(environment_cf.attribute_getter)).to be_blank
              expect(wp_with_environment.send(environment_cf.attribute_getter)).to be_present
            end
          end

          context "when the custom field from stage 5 is missing" do
            before { jira_import.update!(system_field_custom_fields: {}) }

            it "ignores the environment field" do
              create_work_packages
              work_package = WorkPackage.find("DPPP-6")
              expect(work_package.type_variant.custom_field_ids).not_to include(environment_cf.id)
            end
          end

          context "when the import is configured to exclude resolution fields" do
            let(:jira) { create(:jira, exclude_resolution_fields: true) }

            it "still imports the environment" do
              create_work_packages
              work_package = WorkPackage.find("DPPP-6")
              expect(work_package.type_variant.custom_field_ids).to include(environment_cf.id)
              expect(work_package.send(environment_cf.attribute_getter)).to be_present
            end
          end
        end

        context "when an issue's environment is blank" do
          let(:jira_issue_payload) do
            super().tap { |payload| payload["fields"]["environment"] = " \t\r\n " }
          end

          it "does not add an environment field" do
            create_work_packages
            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.type_variant.custom_field_ids).not_to include(environment_cf.id)
          end
        end

        it "does not add an environment field when no issue has the field set" do
          create_work_packages
          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.type_variant.custom_field_ids).not_to include(environment_cf.id)
        end
      end

      context "with the votes field" do
        context "when an issue has votes" do
          let(:jira_issue_payload) do
            super().tap { |payload| payload["fields"]["votes"]["votes"] = 3 }
          end

          it "stores the number of votes" do
            create_work_packages
            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.send(votes_cf.attribute_getter)).to eq(3)
          end

          context "when nobody voted on some issues" do
            let!(:jira_issue2) do
              payload = jira_issue_payload.deep_dup
              payload["id"] = "10406"
              payload["key"] = "DPPP-7"
              payload["fields"]["votes"]["votes"] = 0
              create(:jira_issue, jira_import:, origin_id: "10406", jira_project:, payload:)
            end

            it "adds the field to their type and leaves it empty" do
              create_work_packages
              work_package = WorkPackage.find("DPPP-7")
              expect(work_package.type_variant.custom_field_ids).to include(votes_cf.id)
              expect(work_package.send(votes_cf.attribute_getter)).to be_nil
            end
          end
        end

        it "does not add the field when nobody voted" do
          create_work_packages
          work_package = WorkPackage.find("DPPP-6")
          expect(work_package.type_variant.custom_field_ids).not_to include(votes_cf.id)
        end
      end

      context "with several system fields set on the same issue" do
        let(:jira_issue_payload) do
          super().tap do |payload|
            payload["fields"]["resolutiondate"] = "2026-09-12T12:18:05.851+0000"
            payload["fields"]["environment"] = "*Browser:* Firefox 140"
          end
        end

        it "stores every system field on the work package" do
          create_work_packages
          work_package = WorkPackage.find("DPPP-6")

          expect(work_package.type_variant.custom_field_ids)
            .to include(resolution_date_cf.id, environment_cf.id)
          expect(work_package.send(resolution_date_cf.attribute_getter)).to eq(Time.utc(2026, 9, 12, 12, 18, 5))
          expect(work_package.send(environment_cf.attribute_getter)).to eq("**Browser:** Firefox 140")
        end
      end

      context "with reporter" do
        context "with a reporter set" do
          let(:op_reporter) { create(:user, status: :locked) }
          let(:jira_reporter) { create(:jira_user, jira_import:, origin_id: "JIRAUSER_REPORTER", payload: jira_user_payload) }
          let(:jira_issue_payload) { super().deep_merge("fields" => { "reporter" => { "key" => jira_reporter.origin_id } }) }

          before do
            create(:jira_open_project_reference,
                   jira_import:,
                   jira_entity_class: "Import::JiraUser",
                   jira_entity_id: jira_reporter.id.to_s,
                   op_entity_class: "User",
                   op_entity_id: op_reporter.id.to_s)
          end

          it "sets the reporter on the work package" do
            create_work_packages
            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.author).to eq(op_user)
            expect(work_package.reporter).to eq(op_reporter)
          end
        end

        context "with no reporter set" do
          let(:jira_issue_payload) { super().deep_merge("fields" => { "reporter" => nil }) }

          it "leaves the reporter empty" do
            create_work_packages
            work_package = WorkPackage.find("DPPP-6")
            expect(work_package.reporter).to be_nil
          end
        end
      end

      context "with watchers" do
        let(:locked_op_user) { create(:user, status: :locked) }
        let(:jira_issue_payload) do
          super().merge(
            "watchers" => [
              { "key" => "JIRAUSER_WATCHER" },
              { "key" => "JIRAUSER10000" },
              { "key" => "JIRAUSER_UNKNOWN" }
            ]
          )
        end

        before do
          jira_user = create(:jira_user, jira_import:, origin_id: "JIRAUSER_WATCHER", payload: jira_user_payload)
          create(:jira_open_project_reference,
                 jira_import:,
                 jira_entity_class: "Import::JiraUser",
                 jira_entity_id: jira_user.id.to_s,
                 op_entity_class: "User",
                 op_entity_id: locked_op_user.id.to_s)
        end

        it "adds the existing users as watchers to the work package, even if they are still locked" do
          expect { create_work_packages }.to change(Watcher, :count).by(2)

          expect(WorkPackage.find("DPPP-6").watcher_users).to contain_exactly(locked_op_user, op_user)
        end

        it "makes the watchers members of the project" do
          create_work_packages

          project = Project.find_by!(identifier: jira_project_key)
          expect(Member.where(project:, principal: locked_op_user)).to exist
        end

        context "when the author is not listed as a watcher in jira" do
          let(:jira_issue_payload) { super().merge("watchers" => [{ "key" => "JIRAUSER_UNKNOWN" }]) }

          it "still adds them as a watcher" do
            expect { create_work_packages }.to change(Watcher, :count).by(1)

            expect(WorkPackage.find("DPPP-6").watcher_users).to contain_exactly(op_user)
          end
        end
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

    context "when cursor is set" do
      let!(:jira_issue2) do
        payload = jira_issue_payload.deep_dup
        payload["id"] = "10406"
        payload["key"] = "DPPP-7"
        create(:jira_issue,
               jira_import:,
               origin_id: "10406",
               jira_project:,
               payload:)
      end

      let!(:jira_issue3) do
        payload = jira_issue_payload.deep_dup
        payload["id"] = "10407"
        payload["key"] = "DPPP-8"
        create(:jira_issue,
               jira_import:,
               origin_id: "10407",
               jira_project:,
               payload:)
      end

      it "calculates progress based on cursor position" do
        jira_import.set_job_cursor(job, jira_issue2.id)

        progress = job.progress
        expect(progress[:total]).to eq(3)
        expect(progress[:current]).to eq(2)
        expect(progress[:percentage]).to eq(66.67)
      end

      it "returns 100% when all issues are processed" do
        jira_import.set_job_cursor(job, jira_issue3.id)

        progress = job.progress
        expect(progress[:total]).to eq(3)
        expect(progress[:current]).to eq(3)
        expect(progress[:percentage]).to eq(100.0)
      end
    end
  end
end
