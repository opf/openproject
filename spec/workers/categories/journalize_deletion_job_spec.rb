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

RSpec.describe Categories::JournalizeDeletionJob, type: :job, with_settings: { journal_aggregation_time_minutes: 0 } do
  shared_let(:admin) { create(:admin) }

  let(:category) { create(:category) }
  let(:work_packages) do
    create_list(:work_package, 2, project: category.project, category:, journals: { 10.minutes.ago => { user: admin } })
  end
  let(:category_id) { category.id }
  let(:category_name) { category.name }
  let(:user_id) { admin.id }
  let(:cause) do
    { "type" => "category_deleted", "category_ids" => [category_id], "category_names" => [category_name] }
  end

  def perform
    described_class.perform_now(work_package_ids: work_packages.map(&:id), category_id:, category_name:, user_id:)
  end

  before do
    work_packages
    category.destroy
  end

  it "writes one journal per work package" do
    expect { perform }.to change(Journal, :count).by(2)
  end

  it "records the deleted category as the cause of each journal" do
    perform

    expect(work_packages.map { it.reload.last_journal.cause }).to all(eq(cause))
  end

  it "adds no further journal when run again" do
    perform

    expect { perform }.not_to change(Journal, :count)
  end

  context "when subscribed to journal creation events" do
    let(:events) { [] }
    let!(:subscription) { OpenProject::Notifications.subscribe(OpenProject::Events::JOURNAL_CREATED) { events << it } }

    after { OpenProject::Notifications.unsubscribe(OpenProject::Events::JOURNAL_CREATED, subscription) }

    it "publishes no event" do
      perform

      expect(events).to be_empty
    end
  end

  context "when the journal already lists this category among two deleted ones",
          with_settings: { journal_aggregation_time_minutes: 5 } do
    let(:other_category) { create(:category, project: category.project) }
    let(:work_package) { work_packages.first.reload }

    before do
      other_category.destroy
      described_class.perform_now(work_package_ids: [work_package.id], category_id:, category_name:, user_id:)
      described_class.perform_now(work_package_ids: [work_package.id],
                                  category_id: other_category.id,
                                  category_name: other_category.name,
                                  user_id:)
    end

    it "adds no journal when run again for the first category" do
      expect { perform }.not_to change { work_package.journals.count }
    end
  end

  context "when a work package was deleted before the job runs" do
    before { work_packages.first.reload.destroy }

    it "journals the remaining work package" do
      expect { perform }.to change { work_packages.last.journals.count }.by(1)
    end
  end

  context "when another user saves the work package between the deletion and the job run" do
    let(:other_user) { create(:user) }
    let(:work_package) { work_packages.first.reload }

    before do
      User.execute_as(other_user) { work_package.update!(subject: "Edited meanwhile") }
    end

    it "journals the cause on top of that save's journal, which carries the category change" do
      expect { perform }.to change { work_package.journals.count }.by(1)

      expect(work_package.journals[-2].user).to eq(other_user)
      expect(work_package.journals[-2].details).to include("categories")
      expect(work_package.last_journal.user).to eq(admin)
      expect(work_package.last_journal.cause).to eq(cause)
    end
  end

  context "when the user no longer exists" do
    let(:user_id) { 0 }

    it "authors the journals as the deleted user" do
      perform

      expect(work_packages.first.reload.last_journal.user).to eq(DeletedUser.first)
    end
  end
end
