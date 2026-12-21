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
require Rails.root.join("db/migrate/20261217120000_delete_journals_without_data.rb")

RSpec.describe DeleteJournalsWithoutData, type: :model do
  include_context "with journal data on journals"

  subject(:execute_migration) { ActiveRecord::Migration.suppress_messages { described_class.new.up } }

  let(:work_package) do
    create(:work_package,
           journals: {
             3.days.ago => {},
             2.days.ago => { subject: "Second" },
             1.day.ago => { subject: "Third" }
           })
  end
  let(:other_work_package) { nil }
  let(:attachment) { nil }
  let(:journals) { work_package.journals.order(:version).to_a }
  let(:periods_before) { journals.map(&:validity_period) }

  before do
    work_package
    other_work_package
    attachment
    move_journal_data_back_to_journals
    journals
  end

  def break_journal(journal)
    Journal::WorkPackageJournal.where(id: journal.data_id).delete_all
  end

  def remaining
    work_package.journals.reload.order(:version).to_a
  end

  context "with an intact history" do
    it "keeps every journal and period" do
      periods_before
      execute_migration

      expect(remaining.map(&:validity_period)).to eq(periods_before)
    end
  end

  context "when a journal in the middle has no data" do
    let(:custom_field) { create(:string_wp_custom_field) }
    let(:attachment) { create(:attachment, container: work_package) }

    before do
      periods_before

      broken = journals[1]
      Journal::CustomizableJournal.create!(journal_id: broken.id, custom_field_id: custom_field.id, value: "x")
      create(:notification, journal: broken, resource: work_package)
      create(:emoji_reaction, reactable: broken)
      create(:emoji_reaction, reactable: journals[0])
      attachment.update_columns(container_type: "Journal", container_id: broken.id)

      break_journal(broken)
    end

    it "deletes the journal and what references it, detaches its attachments" do
      execute_migration

      broken_id = journals[1].id
      expect(remaining.map(&:id)).to eq([journals[0].id, journals[2].id])
      expect(Journal::CustomizableJournal.where(journal_id: broken_id)).to be_empty
      expect(Notification.where(journal_id: broken_id)).to be_empty
      expect(EmojiReaction.where(reactable_type: "Journal").pluck(:reactable_id)).to eq([journals[0].id])
      expect(Attachment.where(container_id: nil, container_type: nil).count).to eq(1)
    end

    it "extends the predecessor up to the successor" do
      execute_migration

      first, third = remaining
      expect(first.validity_period.begin).to eq(periods_before[0].begin)
      expect(first.validity_period.end).to eq(periods_before[2].begin)
      expect(third.validity_period).to eq(periods_before[2])
    end
  end

  context "when the last journal has no data" do
    before do
      periods_before
      break_journal(journals[2])
    end

    it "leaves the predecessor open-ended" do
      execute_migration

      first, second = remaining
      expect(first.validity_period).to eq(periods_before[0])
      expect(second.validity_period.begin).to eq(periods_before[1].begin)
      expect(second.validity_period.end).to eq(periods_before[2].end)
    end
  end

  context "when the first journal has no data" do
    before do
      periods_before
      break_journal(journals[0])
    end

    it "lets the successor start where the history started" do
      execute_migration

      second, third = remaining
      expect(second.validity_period.begin).to eq(periods_before[0].begin)
      expect(second.validity_period.end).to eq(periods_before[1].end)
      expect(third.validity_period).to eq(periods_before[2])
    end
  end

  context "when the data table of a journal type no longer exists" do
    let(:other_work_package) { create(:work_package, journals: { 2.days.ago => {}, 1.day.ago => {} }) }

    before do
      periods_before
      other_work_package.journals.update_all(data_type: "Journal::MeetingContentJournal",
                                             journable_type: "MeetingContent")
    end

    it "deletes every journal of that type and leaves the others alone" do
      execute_migration

      expect(Journal.where(journable_type: "MeetingContent")).to be_empty
      expect(remaining.map(&:validity_period)).to eq(periods_before)
    end
  end
end
