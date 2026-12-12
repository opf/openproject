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

RSpec.describe MeetingAgendaItems::MoveToCurrentMeetingService do
  shared_let(:project) { create(:project, enabled_module_names: %i[meetings]) }
  shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }

  let(:meeting) { create(:meeting, project:) }
  let(:meeting_agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section: meeting.backlog) }
  let(:service) { described_class.new(user:, meeting_agenda_item:, meeting:) }

  subject(:service_call) { service.call }

  def after_validation(&)
    allow(service).to receive(:refusal_message).and_wrap_original do |original|
      original.call.tap(&)
    end
  end

  context "with sections in the meeting" do
    let!(:section_one) { create(:meeting_section, meeting:) }
    let!(:section_two) { create(:meeting_section, meeting:) }
    let!(:last_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_two) }

    it "appends the item to the last section", :aggregate_failures do
      expect(service_call).to be_success
      expect(service_call.result).to eq(meeting_agenda_item)
      expect(section_two.agenda_items.reload.map(&:id)).to eq([last_item.id, meeting_agenda_item.id])
    end

    it "appends to a section added after validation" do
      section_three = nil
      after_validation { section_three = create(:meeting_section, meeting:) }

      expect(service_call).to be_success
      expect(meeting_agenda_item.reload.meeting_section).to eq(section_three)
    end

    it "appends to the remaining last section when the last one is deleted after validation" do
      after_validation { MeetingSection.where(id: section_two.id).delete_all }

      expect(service_call).to be_success
      expect(meeting_agenda_item.reload.meeting_section).to eq(section_one)
    end

    it "fails for an item moved out of the backlog after validation", :aggregate_failures do
      after_validation do
        MeetingAgendaItem.find(meeting_agenda_item.id).tap(&:remove_from_list).update!(meeting_section: section_one)
      end

      expect(service_call).to be_failure
      expect(service_call.message).to eq(I18n.t(:error_agenda_item_moved))
      expect(meeting_agenda_item.reload.meeting_section).to eq(section_one)
      expect(section_two.agenda_items.reload.map(&:id)).to eq([last_item.id])
    end

    it "fails when the lock cannot be acquired", :aggregate_failures do
      allow(OpenProject::Mutex).to receive(:with_advisory_lock_transaction).and_return(false)

      expect(service_call).to be_failure
      expect(service_call.message).to eq(I18n.t(:notice_locking_conflict))
      expect(meeting_agenda_item.reload.meeting_section).to eq(meeting.backlog)
    end

    it "fails for an item not in the backlog", :aggregate_failures do
      service = described_class.new(user:, meeting_agenda_item: last_item, meeting:)

      call = service.call

      expect(call).to be_failure
      expect(call.message).to eq(I18n.t(:text_agenda_item_not_in_backlog))
      expect(last_item.reload.meeting_section).to eq(section_two)
    end

    it "fails in a closed meeting", :aggregate_failures do
      meeting.update_column(:state, Meeting.states[:closed])

      expect(service_call).to be_failure
      expect(meeting_agenda_item.reload.meeting_section).to eq(meeting.backlog)
    end
  end

  context "without sections in the meeting" do
    it "creates the default section for the item", :aggregate_failures do
      expect(service_call).to be_success

      section = meeting.sections.reload.sole
      expect(section).to be_untitled
      expect(meeting_agenda_item.reload.meeting_section).to eq(section)
    end

    it "shares the default section another move created after validation", :aggregate_failures do
      other_item = create(:meeting_agenda_item, meeting:, meeting_section: meeting.backlog)
      after_validation do
        described_class.new(user:, meeting_agenda_item: other_item, meeting:).call
      end

      expect(service_call).to be_success

      section = meeting.sections.reload.sole
      expect(section.agenda_items.map(&:id)).to eq([other_item.id, meeting_agenda_item.id])
    end
  end

  context "within a meeting series" do
    let(:recurring_meeting) { create(:recurring_meeting, project:) }
    let(:template) { recurring_meeting.template }
    let(:meeting) { create(:recurring_meeting_occurrence, project:, recurring_meeting:) }
    let(:meeting_agenda_item) { create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog) }

    it "moves the series backlog item into the occurrence", :aggregate_failures do
      expect(service_call).to be_success
      expect(meeting_agenda_item.reload).to have_attributes(meeting:, meeting_section: meeting.sections.sole)
    end

    context "with an attachment of the series referenced in the notes" do
      let(:attachment) { create(:attachment, container: template, filename: "test.png", author: user) }

      before do
        meeting_agenda_item.update_column(:notes, "![test](/api/v3/attachments/#{attachment.id}/content)")
      end

      it "copies the attachment to the occurrence and references the copy", :aggregate_failures do
        expect(service_call).to be_success

        copy = meeting.attachments.sole
        expect(meeting_agenda_item.reload.notes).to eq("![test](/api/v3/attachments/#{copy.id}/content)")
        expect(meeting.journals.last.attachable_journals.pluck(:attachment_id)).to contain_exactly(copy.id)
      end
    end

    context "with a linked work package" do
      let(:work_package) { create(:work_package, project:) }
      let!(:meeting_agenda_item) do
        create(:wp_meeting_agenda_item, meeting: template, meeting_section: template.backlog, work_package:)
      end

      it "journals the move on the work package", :aggregate_failures do
        expect { service_call }.to change { work_package.journals.count }.by(1)
        expect(work_package.journals.last.cause).to include("type" => "meeting_agenda_item_moved")
      end
    end

    it "fails for the backlog of another series", :aggregate_failures do
      other_occurrence = create(:recurring_meeting_occurrence, project:)
      call = described_class.new(user:, meeting_agenda_item:, meeting: other_occurrence).call

      expect(call).to be_failure
      expect(meeting_agenda_item.reload.meeting_section).to eq(template.backlog)
    end
  end
end
