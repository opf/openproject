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

RSpec.describe CustomFields::DeleteService, with_settings: { journal_aggregation_time_minutes: 0 } do
  shared_let(:admin) { create(:admin) }
  shared_let(:editor) { create(:user) }

  let(:project) { create(:project) }
  let(:project_without_value) { create(:project) }
  let(:custom_field) { create(:string_project_custom_field, projects: [project, project_without_value]) }
  let(:custom_field_key) { "custom_fields_#{custom_field.id}" }

  subject(:service_call) do
    User.execute_as(admin) { described_class.new(user: admin, model: custom_field).call }
  end

  before do
    User.execute_as(editor) do
      Project.find(project.id).update!(custom_field_values: { custom_field.id => "10" })
    end
  end

  it "enqueues journalizing the projects that had a value, credited to the deleting user" do
    service_call

    expect(CustomFields::JournalizeProjectDeletionJob)
      .to have_been_enqueued.with(project_ids: [project.id], user_id: admin.id)
  end

  it "leaves out projects whose value for the field is empty" do
    create(:custom_value, customized: project_without_value, custom_field:, value: "")

    service_call

    expect(CustomFields::JournalizeProjectDeletionJob)
      .to have_been_enqueued.with(project_ids: [project.id], user_id: admin.id)
  end

  it "enqueues one job per slice of projects" do
    stub_const("#{described_class}::PROJECTS_PER_JOB", 1)
    User.execute_as(editor) do
      Project.find(project_without_value.id).update!(custom_field_values: { custom_field.id => "20" })
    end

    service_call

    expect(CustomFields::JournalizeProjectDeletionJob).to have_been_enqueued.twice
  end

  it "locks the custom field" do
    allow(custom_field).to receive(:lock!).and_call_original

    service_call

    expect(custom_field).to have_received(:lock!)
  end

  it "treats a custom field already deleted by a concurrent request as deleted" do
    ProjectCustomFieldProjectMapping.where(custom_field_id: custom_field.id).delete_all
    CustomField.where(id: custom_field.id).delete_all

    expect(service_call).to be_success
    expect(CustomFields::JournalizeProjectDeletionJob).not_to have_been_enqueued
  end

  context "when no project has a value for the field" do
    let(:custom_field) { create(:string_project_custom_field, projects: [project_without_value]) }

    before { CustomValue.where(custom_field:).delete_all }

    it "enqueues nothing" do
      service_call

      expect(CustomFields::JournalizeProjectDeletionJob).not_to have_been_enqueued
    end
  end

  context "when a project only has a comment for the field" do
    let(:custom_field) do
      create(:string_project_custom_field, :has_comment, projects: [project, project_without_value])
    end

    before do
      User.execute_as(editor) do
        Project.find(project_without_value.id).update!(custom_comments: { custom_field.id => "A comment" })
      end
    end

    it "enqueues journalizing that project as well" do
      service_call

      expect(CustomFields::JournalizeProjectDeletionJob)
        .to have_been_enqueued.with(project_ids: contain_exactly(project.id, project_without_value.id),
                                    user_id: admin.id)
    end
  end

  context "when a project only has an empty comment for the field" do
    let(:custom_field) do
      create(:string_project_custom_field, :has_comment, projects: [project, project_without_value])
    end

    before do
      create(:custom_comment, customized: project_without_value, custom_field:, text: "")
    end

    it "leaves out that project" do
      service_call

      expect(CustomFields::JournalizeProjectDeletionJob)
        .to have_been_enqueued.with(project_ids: [project.id], user_id: admin.id)
    end
  end

  context "when the custom field cannot be destroyed" do
    before { allow(custom_field).to receive(:destroy).and_return(false) }

    it "fails and enqueues nothing" do
      expect(service_call).to be_failure
      expect(CustomFields::JournalizeProjectDeletionJob).not_to have_been_enqueued
    end
  end

  context "for a custom field that is not a project custom field" do
    let(:custom_field) { create(:user_custom_field) }

    before do
      Project.find(project.id).custom_values.delete_all
      create(:custom_value, customized: editor, custom_field:, value: "30")
    end

    it "enqueues nothing" do
      service_call

      expect(CustomFields::JournalizeProjectDeletionJob).not_to have_been_enqueued
    end
  end

  it "does not attribute the removal to the next change of the project" do
    perform_enqueued_jobs { service_call }

    expect(project.last_journal.user).to eq(admin)
    expect(project.last_journal.details).to include(custom_field_key => ["10", nil])

    User.execute_as(editor) do
      Project.find(project.id).update!(name: "Renamed")
    end

    expect(project.last_journal.user).to eq(editor)
    expect(project.last_journal.details).to include("name")
    expect(project.last_journal.details).not_to have_key(custom_field_key)
  end
end
