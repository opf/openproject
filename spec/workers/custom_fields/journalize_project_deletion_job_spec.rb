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

RSpec.describe CustomFields::JournalizeProjectDeletionJob, type: :job, with_settings: { journal_aggregation_time_minutes: 0 } do
  shared_let(:admin) { create(:admin) }
  shared_let(:editor) { create(:user) }

  let(:project) { create(:project) }
  let(:project_without_value) { create(:project) }
  let(:custom_field) { create(:string_project_custom_field, projects: [project, project_without_value]) }
  let(:custom_field_key) { "custom_fields_#{custom_field.id}" }
  let(:user_id) { admin.id }
  let(:comments) { {} }

  def perform
    described_class.perform_now(project_ids: [project.id, project_without_value.id], user_id:)
  end

  before do
    User.execute_as(editor) do
      Project.find(project.id).update!(custom_field_values: { custom_field.id => "10" }, custom_comments: comments)
    end
    custom_field.destroy!
  end

  it "journals the removed value, credited to the given user" do
    expect { perform }.to change { project.journals.count }.by(1)

    expect(project.last_journal.user).to eq(admin)
    expect(project.last_journal.details).to include(custom_field_key => ["10", nil])
  end

  it "does not journal projects without a change" do
    expect { perform }.not_to change { project_without_value.journals.count }
  end

  it "journals each project while holding the project's lock" do
    allow(OpenProject::Mutex).to receive(:with_advisory_lock_transaction).and_call_original

    perform

    expect(OpenProject::Mutex).to have_received(:with_advisory_lock_transaction).with(project)
  end

  it "adds no further journal when run again with the same arguments" do
    perform

    expect { perform }.not_to change(Journal, :count)
  end

  context "when the field had a comment" do
    let(:custom_field) do
      create(:string_project_custom_field, :has_comment, projects: [project, project_without_value])
    end

    let(:comments) { { custom_field.id => "A comment" } }

    it "journals the removed comment, credited to the given user" do
      perform

      expect(project.last_journal.user).to eq(admin)
      expect(project.last_journal.details).to include("custom_comment_#{custom_field.id}" => ["A comment", nil])
    end
  end

  context "when the user no longer exists" do
    let(:user_id) { 0 }

    it "credits the journal to the deleted user" do
      perform

      expect(project.last_journal.user).to eq(DeletedUser.first)
    end
  end
end
