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

RSpec.describe Import::JiraProjectsMetaDataJob do
  shared_let(:author) { create(:admin) }

  let(:jira_import) do
    create(:jira_import, jira: create(:jira), author:,
                         projects: [{ "id" => "10000", "key" => "DPPP" }, { "id" => "10001", "key" => "KIW" }])
  end

  describe "#perform" do
    let(:jira_client) { instance_double(Import::JiraClient, project_statuses: [], issues: { "total" => 0 }) }
    let(:import_error) { jira_import.reload.last_transition.metadata["error"] }

    before do
      allow(Import::JiraImportStateMachine).to receive(:enqueued_job_id).and_return("stubbed-job-id")
      allow(Import::JiraClient).to receive(:new).and_return(jira_client)
      login_as(author)
      %w[instance_meta_fetching instance_meta_done configuring projects_meta_fetching].each do |state|
        jira_import.transition_to!(state)
      end
    end

    context "when Jira cannot be reached" do
      before do
        allow(jira_client).to receive(:project_statuses).and_raise("Jira answered 500")
        described_class.perform_now(jira_import.id)
      end

      it "transitions the import to projects_meta_error" do
        expect(jira_import.reload.current_state).to eq("projects_meta_error")
        expect(import_error).to eq("Jira answered 500")
      end
    end

    describe "checking the selected project keys" do
      let(:projects_in_jira) do
        { "10000" => { "name" => "Demo project", "key" => "DPPP" },
          "10001" => { "name" => "Kiwi project", "key" => "KIW" } }
      end

      before do
        allow(jira_client).to receive(:project) { |id| projects_in_jira.fetch(id) }
      end

      context "when no selected key is used in OpenProject" do
        before { described_class.perform_now(jira_import.id) }

        it "fetches the meta data without asking Jira for the projects again" do
          expect(jira_import.reload.current_state).to eq("projects_meta_done")
          expect(jira_client).not_to have_received(:project)
        end
      end

      context "when selected keys are used by OpenProject projects" do
        before do
          create(:project, identifier: "DPPP")
          create(:project, identifier: "KIW")
          described_class.perform_now(jira_import.id)
        end

        it "fails before fetching the meta data, naming each Jira project with its key" do
          expect(jira_import.reload.current_state).to eq("projects_meta_error")
          expect(import_error).to eq(
            "The keys of these Jira projects are already used as project identifiers in OpenProject: " \
            "Demo project (DPPP) and Kiwi project (KIW). Change the keys in Jira, delete the OpenProject projects " \
            "with those identifiers or remove the projects from the selection, then click on Retry."
          )
          expect(jira_client).not_to have_received(:project_statuses)
        end
      end

      context "when a renamed project used a selected key before" do
        before do
          create(:project, identifier: "DPPP").update!(identifier: "RENAMED")
          described_class.perform_now(jira_import.id)
        end

        it "treats the key as taken" do
          expect(import_error).to eq(
            "The key of this Jira project is already used as a project identifier in OpenProject: " \
            "Demo project (DPPP). Change the key in Jira, delete the OpenProject project " \
            "with that identifier or remove the project from the selection, then click on Retry."
          )
        end
      end

      context "when a taken key was changed in Jira after the selection" do
        let(:projects_in_jira) { { "10000" => { "name" => "Demo project", "key" => "DPPPNEW" } } }

        before do
          create(:project, identifier: "DPPP")
          described_class.perform_now(jira_import.id)
        end

        it "asks Jira again only for that project and fetches the meta data" do
          expect(jira_import.reload.current_state).to eq("projects_meta_done")
          expect(jira_client).to have_received(:project).once.with("10000")
        end
      end
    end
  end

  context "when GoodJob's concurrency limit is exceeded" do
    let(:job) { described_class.new(jira_import.id) }

    it "retries through GoodJob instead of failing the import" do
      allow(job).to receive(:retry_job)

      job.rescue_with_handler(GoodJob::ActiveJobExtensions::Concurrency::ConcurrencyExceededError.new)

      expect(job).to have_received(:retry_job)
    end
  end
end
