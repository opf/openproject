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

RSpec.shared_examples "a job journalizing a record deletion" do
  it "writes one journal per work package, authored by the user, with the deletion as cause" do
    expect { perform }.to change(Journal, :count).by(2)

    work_packages.each do |work_package|
      journal = work_package.reload.last_journal
      expect(journal.user).to eq(admin)
      expect(journal.cause).to eq(cause)
    end
  end

  it "adds no further journal when run again" do
    perform

    expect { perform }.not_to change(Journal, :count)
  end

  context "when a journal already carries the deletion cause without the record's name" do
    before do
      perform
      work_packages.each do |work_package|
        journal = work_package.reload.last_journal
        journal.update_column(:cause, journal.cause.reject { |key, _| key.end_with?("_names") })
      end
    end

    it "adds no journal" do
      expect { perform }.not_to change(Journal, :count)
    end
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

  context "when a work package was deleted before the job runs" do
    before { work_packages.first.reload.destroy }

    it "journals the remaining work package" do
      expect { perform }.to change { work_packages.last.journals.count }.by(1)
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
