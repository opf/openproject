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

RSpec.describe MeetingAgendaItems::DropService do
  shared_let(:project) { create(:project, enabled_module_names: %i[meetings]) }
  shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }

  let(:page_meeting) { meeting }

  subject(:service_call) do
    described_class
      .new(user:, meeting_agenda_item:, page_meeting:)
      .call(list_id: list_id.to_s, prev_id: prev_id.to_s)
  end

  context "within a one-time meeting" do
    let(:meeting) { create(:meeting, project:) }
    let!(:section_one) { create(:meeting_section, meeting:) }
    let!(:section_two) { create(:meeting_section, meeting:) }
    let!(:first_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_one) }
    let!(:meeting_agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_one) }
    let!(:target_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_two) }
    let(:list_id) { section_two.id }
    let(:prev_id) { "" }

    context "when moving the item to the top of another section" do
      it "moves the agenda item and returns the section change details", :aggregate_failures do
        expect(service_call).to be_success

        expect(meeting_agenda_item.reload).to have_attributes(meeting_section: section_two, position: 1)
        expect(target_item.reload.position).to eq(2)
        expect(service_call.result).to include(section_changed: true, current_section: section_two,
                                               old_section: section_one)
      end

      it "closes the gap in the old section" do
        lower_item = create(:meeting_agenda_item, meeting:, meeting_section: section_one)

        expect(service_call).to be_success
        expect(section_one.agenda_items.reload.map { [it.id, it.position] })
          .to eq([[first_item.id, 1], [lower_item.id, 2]])
      end

      it "journals the meeting with the agenda item in its new section", :aggregate_failures,
         with_settings: { journal_aggregation_time_minutes: 0 } do
        meeting.touch_and_save_journals

        expect { service_call }.to change { meeting.journals.count }.by(1)

        expect(meeting.journals.last.agenda_item_journals.find_by(agenda_item_id: meeting_agenda_item.id))
          .to have_attributes(meeting_section_id: section_two.id, position: 1)
      end
    end

    context "when moving the item after an anchor in the target section" do
      let(:prev_id) { target_item.id }

      it "places it below the anchor", :aggregate_failures do
        expect(service_call).to be_success

        expect(section_two.agenda_items.reload.map(&:id)).to eq([target_item.id, meeting_agenda_item.id])
        expect(section_one.agenda_items.reload.map(&:id)).to eq([first_item.id])
      end
    end

    context "when moving the item within the same section" do
      let(:list_id) { section_one.id }

      it "updates the position without changing the section", :aggregate_failures do
        expect(service_call).to be_success

        expect(meeting_agenda_item.reload).to have_attributes(meeting_section: section_one, position: 1)
        expect(first_item.reload.position).to eq(2)
        expect(service_call.result).to include(section_changed: false, current_section: section_one)
      end
    end

    context "when moving the item into the backlog" do
      let(:list_id) { meeting.backlog.id }

      it "moves it into the meeting's backlog", :aggregate_failures do
        expect(service_call).to be_success
        expect(meeting_agenda_item.reload.meeting_section).to eq(meeting.backlog)
      end
    end

    context "when the anchor does not belong to the target section" do
      let(:prev_id) { first_item.id }

      it "fails without a partial move", :aggregate_failures do
        expect(service_call).to be_failure
        expect(service_call.message).to eq(I18n.t(:error_invalid_list_move_anchor))
        expect(meeting_agenda_item.reload).to have_attributes(meeting_section: section_one, position: 2)
      end
    end

    context "when a concurrent move took the item to the target section already" do
      before do
        MeetingAgendaItem.find(meeting_agenda_item.id).tap(&:remove_from_list).update!(meeting_section: section_two)
      end

      it "fails without renumbering either section", :aggregate_failures do
        expect(service_call).to be_failure
        expect(service_call.message).to eq(I18n.t(:error_agenda_item_moved))
        expect(first_item.reload.position).to eq(1)
        expect(section_two.agenda_items.reload.map { [it.id, it.position] })
          .to eq([[target_item.id, 1], [meeting_agenda_item.id, 2]])
      end
    end

    context "when the target section is deleted after validation" do
      let(:service) { described_class.new(user:, meeting_agenda_item:, page_meeting:) }

      before do
        allow(service).to receive(:refusal_message).and_wrap_original do |original|
          original.call.tap { MeetingSection.where(id: section_two.id).delete_all }
        end
      end

      it "fails without moving the item into the deleted section", :aggregate_failures do
        call = service.call(list_id: section_two.id.to_s, prev_id: "")

        expect(call).to be_failure
        expect(meeting_agenda_item.reload).to have_attributes(meeting_section_id: section_one.id, position: 2)
      end
    end

    context "when the item is deleted after validation" do
      let(:service) { described_class.new(user:, meeting_agenda_item:, page_meeting:) }

      before do
        allow(service).to receive(:refusal_message).and_wrap_original do |original|
          original.call.tap { MeetingAgendaItem.where(id: meeting_agenda_item.id).delete_all }
        end
      end

      it "fails with a message that the item no longer exists, leaving its former section intact",
         :aggregate_failures do
        call = service.call(list_id: section_two.id.to_s, prev_id: "")

        expect(call).to be_failure
        expect(call.message).to eq(I18n.t(:error_agenda_item_not_found))
        expect(section_one.agenda_items.reload.map { [it.id, it.position] }).to eq([[first_item.id, 1]])
        expect(section_two.agenda_items.reload.map(&:id)).to eq([target_item.id])
      end
    end

    context "when the item fails its validations on the move" do
      before { meeting_agenda_item.update_column(:duration_in_minutes, 2000) }

      it "fails with each validation message once and leaves the item in place", :aggregate_failures do
        expect(service_call).to be_failure
        expect(service_call.message).to eq("Duration must be less than or equal to 1440.")
        expect(meeting_agenda_item.reload.meeting_section).to eq(section_one)
      end
    end

    context "when the anchor is the item itself" do
      let(:list_id) { section_one.id }
      let(:prev_id) { meeting_agenda_item.id }

      it "fails without mutation", :aggregate_failures do
        expect(service_call).to be_failure
        expect(meeting_agenda_item.reload.position).to eq(2)
      end
    end

    context "when the item belongs to another meeting than the page" do
      let(:other_meeting) { create(:meeting, project:) }
      let!(:meeting_agenda_item) do
        create(:meeting_agenda_item, meeting: other_meeting, meeting_section: create(:meeting_section, meeting: other_meeting))
      end

      it "fails on the update contract without moving the item", :aggregate_failures do
        expect { service_call }.not_to change { meeting_agenda_item.reload.attributes }
        expect(service_call).to be_failure
        expect(service_call.errors.symbols_for(:meeting_section)).to include(:invalid)
      end
    end

    context "when the destination is a section of another meeting" do
      let(:list_id) { create(:meeting_section, meeting: create(:meeting, project:)).id }

      it "fails without changing the agenda item", :aggregate_failures do
        expect { service_call }.not_to change { meeting_agenda_item.reload.attributes }
        expect(service_call).to be_failure
      end
    end

    context "when the destination is unknown" do
      let(:list_id) { MeetingSection.maximum(:id).to_i + 1 }

      it "fails without changing the agenda item", :aggregate_failures do
        expect { service_call }.not_to change { meeting_agenda_item.reload.attributes }
        expect(service_call).to be_failure
      end
    end

    context "when appending to the destination" do
      let!(:last_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_two) }

      subject(:service_call) do
        described_class
          .new(user:, meeting_agenda_item:, page_meeting:)
          .call(list_id: list_id.to_s, append: true)
      end

      it "places the item after the destination's last item" do
        expect(service_call).to be_success
        expect(section_two.agenda_items.reload.map(&:id)).to eq([target_item.id, last_item.id, meeting_agenda_item.id])
      end

      it "resolves the last item when it moves, not when the menu was rendered" do
        last_item.update!(meeting_section: section_one)

        expect(service_call).to be_success
        expect(section_two.agenda_items.reload.map(&:id)).to eq([target_item.id, meeting_agenda_item.id])
      end

      it "appends the second of two moves after the first" do
        other_item = create(:meeting_agenda_item, meeting:, meeting_section: section_one)
        service_call
        described_class.new(user:, meeting_agenda_item: other_item, page_meeting:).call(list_id: list_id.to_s, append: true)

        expect(section_two.agenda_items.reload.map(&:id))
          .to eq([target_item.id, last_item.id, meeting_agenda_item.id, other_item.id])
      end

      context "within the item's own section" do
        let(:list_id) { section_one.id }
        let!(:meeting_agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_one) }
        let!(:later_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_one) }

        it "moves the item to the end" do
          expect(service_call).to be_success
          expect(section_one.agenda_items.reload.map(&:id)).to eq([first_item.id, later_item.id, meeting_agenda_item.id])
        end

        it "fails without moving an item that no longer validates", :aggregate_failures do
          meeting_agenda_item.update_column(:title, "")

          expect(service_call).to be_failure
          expect(service_call.errors.details[:title]).to include(error: :blank)
          expect(section_one.agenda_items.reload.map(&:id)).to eq([first_item.id, meeting_agenda_item.id, later_item.id])
        end
      end
    end

    context "when the user lacks permission" do
      let(:user) { create(:user, member_with_permissions: { project => %i[view_meetings] }) }

      it "fails without changing the agenda item", :aggregate_failures do
        expect { service_call }.not_to change { meeting_agenda_item.reload.attributes }
        expect(service_call).to be_failure
      end
    end

    context "when the meeting is closed" do
      let(:meeting) { create(:meeting, project:, state: :closed) }

      it "fails without changing the agenda item", :aggregate_failures do
        expect { service_call }.not_to change { meeting_agenda_item.reload.attributes }
        expect(service_call).to be_failure
      end
    end

    context "when the meeting sorts its agenda by votes" do
      let(:meeting) { create(:meeting, project:, agenda_sorting_mode: :vote_based) }

      context "and the item is reordered within its section" do
        let(:list_id) { section_one.id }

        it "fails", :aggregate_failures do
          expect(service_call).to be_failure
          expect(service_call.message).to eq(I18n.t("meeting.agenda_sorting.manual_order_disabled"))
        end
      end

      context "and the item moves to another section after a valid anchor" do
        let!(:last_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_two) }
        let(:prev_id) { target_item.id }

        it "appends it, so equal votes rank it last rather than after the anchor", :aggregate_failures do
          expect(service_call).to be_success

          expect(meeting_agenda_item.reload).to have_attributes(meeting_section: section_two, position: 3)
          expect(section_two.ordered_agenda_items.map(&:id)).to eq([target_item.id, last_item.id, meeting_agenda_item.id])
        end
      end

      context "and the item moves to another section after an anchor outside it" do
        let(:prev_id) { first_item.id }

        it "fails without mutation", :aggregate_failures do
          expect(service_call).to be_failure
          expect(meeting_agenda_item.reload.meeting_section).to eq(section_one)
        end
      end
    end
  end

  context "when the item is in a one-time meeting backlog" do
    let(:meeting) { create(:meeting, project:) }
    let(:meeting_agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section: meeting.backlog) }
    let(:target_section) { create(:meeting_section, meeting:) }
    let(:list_id) { target_section.id }
    let(:prev_id) { "" }

    it "moves the item out of the backlog", :aggregate_failures do
      expect(service_call).to be_success
      expect(meeting_agenda_item.reload.meeting_section).to eq(target_section)
    end
  end

  context "within a meeting series" do
    let(:recurring_meeting) { create(:recurring_meeting, project:) }
    let(:template) { recurring_meeting.template }
    let(:meeting) { create(:recurring_meeting_occurrence, project:, recurring_meeting:) }
    let(:prev_id) { "" }

    context "when a series backlog item moves into a section of the occurrence" do
      let(:meeting_agenda_item) { create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog) }
      let(:target_section) { create(:meeting_section, meeting:) }
      let(:list_id) { target_section.id }

      it "moves the item to the occurrence section", :aggregate_failures do
        expect(service_call).to be_success
        expect(meeting_agenda_item.reload).to have_attributes(meeting_section: target_section, meeting:)
      end

      context "with an attachment of the template referenced in the notes" do
        let(:attachment) { create(:attachment, container: template, filename: "test image.png", author: user) }

        before do
          meeting_agenda_item.update_column(:notes, "![test](/api/v3/attachments/#{attachment.id}/content)")
        end

        it "copies the attachment to the occurrence and references the copy", :aggregate_failures do
          expect(service_call).to be_success

          copy = meeting.attachments.sole
          expect(meeting_agenda_item.reload.notes).to eq("![test](/api/v3/attachments/#{copy.id}/content)")
        end

        context "when the occurrence already holds the same file" do
          let!(:existing) { create(:attachment, container: meeting, filename: "test image.png", author: user) }

          it "references the existing attachment instead of copying it again", :aggregate_failures do
            expect(service_call).to be_success

            expect(meeting.attachments).to contain_exactly(existing)
            expect(meeting_agenda_item.reload.notes).to eq("![test](/api/v3/attachments/#{existing.id}/content)")
          end
        end
      end

      it "journals the meeting the item moved to" do
        service_call

        expect(meeting.journals.last.agenda_item_journals.pluck(:agenda_item_id)).to include(meeting_agenda_item.id)
      end
    end

    context "when a series backlog item targets a section of another series" do
      let(:meeting_agenda_item) { create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog) }
      let(:list_id) { create(:meeting_section, meeting: create(:recurring_meeting, project:).template).id }

      it "fails without changing the agenda item", :aggregate_failures do
        expect { service_call }.not_to change { meeting_agenda_item.reload.meeting_section_id }
        expect(service_call).to be_failure
      end
    end

    context "when an occurrence item moves into the series backlog" do
      let(:meeting_section) { create(:meeting_section, meeting:) }
      let(:meeting_agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section:) }
      let(:list_id) { meeting.backlog.id }

      it "moves the item to the template backlog", :aggregate_failures do
        expect(service_call).to be_success
        expect(meeting_agenda_item.reload).to have_attributes(meeting_section: template.backlog, meeting: template)
      end

      context "with an attachment of the occurrence referenced in the notes" do
        let(:attachment) { create(:attachment, container: meeting, filename: "test.png", author: user) }

        before do
          meeting_agenda_item.update_column(:notes, "![test](/api/v3/attachments/#{attachment.id}/content)")
        end

        it "copies the attachment to the template and references the copy", :aggregate_failures do
          expect(service_call).to be_success

          copy = template.attachments.sole
          expect(meeting_agenda_item.reload.notes).to eq("![test](/api/v3/attachments/#{copy.id}/content)")
          expect(template.journals.last.attachable_journals.pluck(:attachment_id)).to contain_exactly(copy.id)
          expect(meeting.attachments).to contain_exactly(attachment)
        end

        context "and in the notes of an outcome" do
          let!(:outcome) do
            create(:meeting_outcome, meeting_agenda_item:,
                                     notes: "![test](/api/v3/attachments/#{attachment.id}/content)")
          end

          it "references the copy from the outcome as well" do
            expect(service_call).to be_success

            copy = template.attachments.sole
            expect(outcome.reload.notes).to eq("![test](/api/v3/attachments/#{copy.id}/content)")
          end
        end

        context "and in the notes of an outcome whose work package was deleted" do
          let!(:outcome) do
            create(:meeting_outcome, meeting_agenda_item:, kind: :work_package, work_package: create(:work_package, project:),
                                     notes: "![test](/api/v3/attachments/#{attachment.id}/content)")
              .tap { it.update_column(:work_package_id, nil) }
          end

          it "references the copy from the outcome as well" do
            expect(service_call).to be_success

            copy = template.attachments.sole
            expect(outcome.reload.notes).to eq("![test](/api/v3/attachments/#{copy.id}/content)")
          end
        end
      end

      it "journals both the occurrence and the template", :aggregate_failures,
         with_settings: { journal_aggregation_time_minutes: 0 } do
        meeting_agenda_item
        meeting.save_journals
        template.save_journals

        expect { service_call }
          .to change { meeting.journals.count }.by(1)
          .and change { template.journals.count }.by(1)

        expect(meeting.journals.last.agenda_item_journals.pluck(:agenda_item_id)).not_to include(meeting_agenda_item.id)
        expect(template.journals.last.agenda_item_journals.pluck(:agenda_item_id)).to include(meeting_agenda_item.id)
      end

      context "with a linked work package" do
        let(:work_package) { create(:work_package, project:) }
        let(:meeting_agenda_item) do
          create(:wp_meeting_agenda_item, meeting:, meeting_section:, work_package:)
        end

        it "journals the move on the work package", :aggregate_failures do
          expect { service_call }.to change { work_package.journals.count }.by(1)
          expect(work_package.journals.last.cause).to include("type" => "meeting_agenda_item_moved")
        end
      end
    end

    context "when an occurrence item targets the backlog of another series" do
      let(:meeting_section) { create(:meeting_section, meeting:) }
      let(:meeting_agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section:) }
      let(:list_id) { create(:recurring_meeting, project:).template.backlog.id }

      it "fails without changing the agenda item", :aggregate_failures do
        expect { service_call }.not_to change { meeting_agenda_item.reload.meeting_section_id }
        expect(service_call).to be_failure
      end
    end
  end
end
