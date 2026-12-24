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

RSpec.describe "Meeting agenda item drops", :skip_csrf, type: :rails_request do
  shared_let(:project) { create(:project, enabled_module_names: %i[meetings]) }
  shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }

  let(:meeting) { create(:meeting, project:) }
  let!(:section_one) { create(:meeting_section, meeting:, title: "One") }
  let!(:section_two) { create(:meeting_section, meeting:, title: "Two") }
  let!(:first_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_one) }
  let!(:second_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_one) }
  let!(:third_item) { create(:meeting_agenda_item, meeting:, meeting_section: section_two) }

  current_user { user }

  def drop(item, params, page_meeting: meeting)
    put drop_project_meeting_agenda_item_path(project, page_meeting, item),
        params:, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def drop_params(list, prev_id: "")
    { list_type: "meeting_agenda_item", list_id: list.id.to_s, prev_id: prev_id.to_s }
  end

  def item_ids(section)
    section.reload.agenda_items.map(&:id)
  end

  it_behaves_like "a sortable list drop endpoint", list_id_scoped: true do
    let(:dragged_id) { first_item.id }
    let(:valid_drop_params) { drop_params(section_one, prev_id: second_item.id) }

    def send_drop(params) = drop(first_item, params)

    def expect_unmoved
      expect(item_ids(section_one)).to eq([first_item.id, second_item.id])
      expect(item_ids(section_two)).to eq([third_item.id])
    end
  end

  it "moves an item after an anchor of another section, morphing the agenda in canonical order", :aggregate_failures do
    drop(first_item, drop_params(section_two, prev_id: third_item.id))

    expect(response).to have_http_status(:ok)
    expect(item_ids(section_one)).to eq([second_item.id])
    expect(item_ids(section_two)).to eq([third_item.id, first_item.id])
    expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-list-component", method: "morph")
    expect(response).to have_turbo_stream(action: "update", target: "meeting-sections-backlogs-container-component",
                                          method: "morph")
    expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-new-button-component")
    expect(response).to have_turbo_stream(action: "update", target: "meetings-side-panel-attachments-component")
    expect(response).to have_turbo_stream(action: "dispatchEvent") do |streams|
      expect(streams.pluck("event-name")).to eq([Meetings::ShowComponent::AGENDA_RECONCILED_EVENT])
    end
    expect(response.body.index("meeting-agenda-item-#{third_item.id}"))
      .to be < response.body.index("meeting-agenda-item-#{first_item.id}")
  end

  it "refuses moving an item deleted in the meantime, streaming the agenda without it", :aggregate_failures do
    first_item.destroy!

    drop(first_item, drop_params(section_two, prev_id: third_item.id))

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include(I18n.t(:error_agenda_item_not_found))
    expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-list-component", method: "morph")
    expect(response).to have_turbo_stream(action: "dispatchEvent") do |streams|
      expect(streams.pluck("event-name")).to eq([Meetings::ShowComponent::AGENDA_RECONCILED_EVENT])
    end
    expect(response.body).not_to include("meeting-agenda-item-#{first_item.id}")
    expect(item_ids(section_two)).to eq([third_item.id])
  end

  it "streams the agenda along with a refusal, so the client drops stale rows and anchors", :aggregate_failures do
    stale_anchor = create(:meeting_agenda_item, meeting:, meeting_section: section_two)
    stale_anchor.destroy!

    drop(first_item, drop_params(section_two, prev_id: stale_anchor.id))

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include(I18n.t(:error_invalid_list_move_anchor))
    expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-list-component", method: "morph")
    expect(response).to have_turbo_stream(action: "update", target: "meeting-sections-backlogs-container-component",
                                          method: "morph")
    expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-new-button-component")
    expect(response).to have_turbo_stream(action: "dispatchEvent") do |streams|
      expect(streams.pluck("event-name")).to eq([Meetings::ShowComponent::AGENDA_RECONCILED_EVENT])
    end
    expect(item_ids(section_one)).to eq([first_item.id, second_item.id])
  end

  it "is forbidden without the permission to manage agendas", :aggregate_failures do
    login_as create(:user, member_with_permissions: { project => %i[view_meetings] })

    drop(first_item, drop_params(section_one, prev_id: second_item.id))

    expect(response).to have_http_status(:forbidden)
    expect(item_ids(section_one)).to eq([first_item.id, second_item.id])
  end

  context "on a meeting without a backlog" do
    let(:foreign_item) { create(:meeting_agenda_item, meeting: create(:meeting, project:)) }

    before do
      meeting.own_backlog.destroy!
      foreign_item.update_column(:meeting_section_id, nil)
    end

    it "does not load an item of another meeting that sits in no section", :aggregate_failures do
      drop(foreign_item, drop_params(section_one))

      expect(response).to have_http_status(:unprocessable_content)
      expect(foreign_item.reload).to have_attributes(meeting_section_id: nil, meeting_id: foreign_item.meeting_id)
      expect(item_ids(section_one)).to eq([first_item.id, second_item.id])
    end
  end

  context "with the only, untitled section" do
    let(:meeting) { create(:meeting, project:) }
    let!(:section_one) { create(:meeting_section, meeting:, title: "") }
    let!(:section_two) { nil }
    let!(:second_item) { nil }
    let!(:third_item) { nil }

    it "renders the empty meeting once its last item leaves for the backlog", :aggregate_failures do
      drop(first_item, drop_params(meeting.backlog))

      expect(response).to have_http_status(:ok)
      expect(MeetingSection.exists?(section_one.id)).to be(false)
      expect(meeting.reload.sections).to be_empty
      expect(response.body).to include("meeting-agenda-items-new-component")
      expect(response.body).not_to include("meeting-sections-show-component-#{section_one.id}")
    end
  end

  context "when the meeting sorts its agenda by votes" do
    let(:meeting) { create(:meeting, project:, agenda_sorting_mode: :vote_based) }
    let!(:backlog_item) { create(:meeting_agenda_item, meeting:, meeting_section: meeting.backlog) }

    it "appends a backlog item dropped into a section and ranks it by votes", :aggregate_failures do
      create(:emoji_reaction, reactable: backlog_item, user:, reaction: :thumbs_up)

      drop(backlog_item, drop_params(section_two))

      expect(response).to have_http_status(:ok)
      expect(backlog_item.reload).to have_attributes(meeting_section: section_two, position: 2)
      expect(section_two.ordered_agenda_items.map(&:id)).to eq([backlog_item.id, third_item.id])
    end

    it "renders no drag handle inside a vote-sorted section, so only the backlog can start a drop", :aggregate_failures do
      get project_meeting_path(project, meeting)

      sortable_ids = response.parsed_body
                             .css("[data-controller~='sortable-lists--item']" \
                                  "[data-sortable-lists--item-type-value='#{MeetingAgendaItem::SORTABLE_LIST_TYPE}']")
                             .pluck("data-sortable-lists--item-id-value")
      expect(sortable_ids).to include(backlog_item.id.to_s)
      expect(sortable_ids).not_to include(first_item.id.to_s, third_item.id.to_s)
    end

    it "422s reordering a vote-sorted item within its section", :aggregate_failures do
      drop(second_item, drop_params(section_one))

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Agenda items are ordered by votes")
      expect(item_ids(section_one)).to eq([first_item.id, second_item.id])
    end

    it "accepts a backlog item anchored inside a vote-sorted section", :aggregate_failures do
      drop(backlog_item, drop_params(section_one, prev_id: first_item.id))

      expect(response).to have_http_status(:ok)
      expect(backlog_item.reload.meeting_section).to eq(section_one)
    end

    it "still rejects an anchor outside the vote-sorted destination", :aggregate_failures do
      drop(backlog_item, drop_params(section_one, prev_id: third_item.id))

      expect(response).to have_http_status(:unprocessable_content)
      expect(backlog_item.reload.meeting_section).to eq(meeting.backlog)
    end
  end

  context "with a meeting series" do
    shared_let(:series) { create(:recurring_meeting, project:) }

    let(:template) { series.template }
    let(:meeting) { create(:recurring_meeting_occurrence, project:, recurring_meeting: series) }
    let(:backlog_item) { create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog) }

    it "moves a series backlog item into a section of the occurrence it is dropped on", :aggregate_failures do
      drop(backlog_item, drop_params(section_two, prev_id: third_item.id))

      expect(response).to have_http_status(:ok)
      expect(backlog_item.reload).to have_attributes(meeting_section: section_two, meeting:)
      expect(item_ids(section_two)).to eq([third_item.id, backlog_item.id])
      expect(response).to have_turbo_stream(action: "update", target: "meetings-side-panel-attachments-component")
    end

    it "reorders the series backlog from an occurrence", :aggregate_failures do
      other_backlog_item = create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog)

      drop(backlog_item, drop_params(template.backlog, prev_id: other_backlog_item.id))

      expect(response).to have_http_status(:ok)
      expect(item_ids(template.backlog)).to eq([other_backlog_item.id, backlog_item.id])
    end

    it "422s without mutation for a section of another occurrence", :aggregate_failures do
      other_occurrence = create(:recurring_meeting_occurrence, project:, recurring_meeting: series,
                                                               start_time: meeting.start_time + 1.week)
      other_section = create(:meeting_section, meeting: other_occurrence)

      drop(backlog_item, drop_params(other_section))

      expect(response).to have_http_status(:unprocessable_content)
      expect(backlog_item.reload.meeting_section).to eq(template.backlog)
    end
  end

  describe "menu moves to the backlog and the current meeting" do
    def move_to_backlog(item, page_meeting: meeting, **params)
      put move_to_backlog_project_meeting_agenda_item_path(project, page_meeting, item, **params),
          headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    def move_to_current_meeting(item, page_meeting: meeting)
      put move_to_current_meeting_project_meeting_agenda_item_path(project, page_meeting, item),
          headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    context "in a one-time meeting" do
      let!(:backlog_item) { create(:meeting_agenda_item, meeting:, meeting_section: meeting.backlog) }

      it "appends an item to the end of the backlog and morphs the agenda" do
        move_to_backlog(first_item)

        expect(response).to have_http_status(:ok)
        expect(item_ids(meeting.backlog)).to eq([backlog_item.id, first_item.id])
        expect(response.body)
          .to include('<turbo-stream action="update" target="meeting-sections-backlogs-container-component" method="morph">')
      end

      it "appends a backlog item to the end of the last section" do
        move_to_current_meeting(backlog_item)

        expect(response).to have_http_status(:ok)
        expect(item_ids(section_two)).to eq([third_item.id, backlog_item.id])
      end

      it "moves the item to the backlog and advances a presentation" do
        move_to_backlog(first_item, presentation_mode: true, started_at: Time.current.iso8601)

        expect(response).to have_http_status(:ok)
        expect(first_item.reload.meeting_section).to eq(meeting.backlog)
        expect(response.body).to include(I18n.t(:text_agenda_item_moved_to_backlog))
        expect(response.body).not_to include("meeting-agenda-items-list-component")
      end

      it "422s moving a backlog item to the backlog, morphing the agenda" do
        move_to_backlog(backlog_item)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(I18n.t(:text_agenda_item_already_in_backlog), "meeting-agenda-items-list-component")
        expect(item_ids(meeting.backlog)).to eq([backlog_item.id])
      end

      it "422s moving an item another user moved to the backlog in the meantime" do
        allow(MeetingAgendaItems::DropService).to receive(:new).and_wrap_original do |original, **kwargs|
          original.call(**kwargs).tap do |service|
            allow(service).to receive(:refusal_message).and_wrap_original do |refusal_message|
              refusal_message.call.tap do
                MeetingAgendaItem.find(first_item.id).tap(&:remove_from_list).update!(meeting_section: meeting.backlog)
              end
            end
          end
        end

        move_to_backlog(first_item)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(I18n.t(:error_agenda_item_moved), "meeting-agenda-items-list-component")
        expect(item_ids(meeting.backlog)).to eq([backlog_item.id, first_item.id])
      end

      it "422s moving an item to the backlog of a meeting without one" do
        backlog_item.destroy!
        meeting.own_backlog.destroy!

        move_to_backlog(first_item)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(I18n.t(:text_meeting_without_backlog))
        expect(item_ids(section_one)).to eq([first_item.id, second_item.id])
      end

      it "422s moving an agenda item to the current meeting" do
        move_to_current_meeting(first_item)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include(I18n.t(:text_agenda_item_not_in_backlog))
        expect(item_ids(section_one)).to eq([first_item.id, second_item.id])
      end

      context "in presentation mode" do
        def present_move_to_backlog(item)
          move_to_backlog(item, presentation_mode: true, started_at: Time.current.iso8601)
        end

        it "refuses an item already in the backlog with a flash alone" do
          present_move_to_backlog(backlog_item)

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include(I18n.t(:text_agenda_item_already_in_backlog))
          expect(response.body).not_to include("meeting-agenda-items-list-component", "meetings-header-component",
                                               "meeting-sections-backlogs-container-component")
        end

        it "refuses an item deleted in the meantime with a flash alone" do
          first_item.destroy!

          present_move_to_backlog(first_item)

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include(I18n.t(:error_agenda_item_not_found))
          expect(response.body).not_to include("meeting-agenda-items-list-component", "meetings-header-component",
                                               "meeting-sections-backlogs-container-component")
        end

        it "refuses a move the service rejects with a flash alone" do
          meeting.update_column(:state, Meeting.states[:closed])

          present_move_to_backlog(first_item)

          expect(response).to have_http_status(:unprocessable_content)
          expect(response.body).to include(I18n.t(:text_agenda_item_not_editable_anymore))
          expect(response.body).not_to include("meeting-agenda-items-list-component")
          expect(first_item.reload.meeting_section).to eq(section_one)
        end
      end
    end

    context "in an occurrence of a series" do
      shared_let(:series) { create(:recurring_meeting, project:) }

      let(:template) { series.template }
      let(:meeting) { create(:recurring_meeting_occurrence, project:, recurring_meeting: series) }
      let!(:backlog_item) { create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog) }

      it "appends an occurrence item to the end of the series backlog" do
        move_to_backlog(first_item)

        expect(response).to have_http_status(:ok)
        expect(first_item.reload).to have_attributes(meeting_section: template.backlog, meeting: template)
        expect(item_ids(template.backlog)).to eq([backlog_item.id, first_item.id])
      end

      it "appends a series backlog item to the end of the occurrence's last section" do
        move_to_current_meeting(backlog_item)

        expect(response).to have_http_status(:ok)
        expect(backlog_item.reload).to have_attributes(meeting_section: section_two, meeting:)
        expect(item_ids(section_two)).to eq([third_item.id, backlog_item.id])
        expect(response).to have_turbo_stream(action: "update", target: "meetings-side-panel-attachments-component")
      end

      it "does not reach a series backlog item from an occurrence of another series" do
        other_series = create(:recurring_meeting, project:)
        other_occurrence = create(:recurring_meeting_occurrence, project:, recurring_meeting: other_series)

        move_to_current_meeting(backlog_item, page_meeting: other_occurrence)

        expect(response).to have_http_status(:unprocessable_content)
        expect(backlog_item.reload.meeting_section).to eq(template.backlog)
      end
    end

    context "in an occurrence without sections" do
      shared_let(:series) { create(:recurring_meeting, project:) }

      let(:template) { series.template }
      let(:meeting) { create(:recurring_meeting_occurrence, project:, recurring_meeting: series) }
      let!(:section_one) { nil }
      let!(:section_two) { nil }
      let!(:first_item) { nil }
      let!(:second_item) { nil }
      let!(:third_item) { nil }
      let(:backlog_item) { create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog) }

      it "creates the default section and morphs the agenda out of its empty state" do
        move_to_current_meeting(backlog_item)

        expect(response).to have_http_status(:ok)
        section = meeting.reload.sections.sole
        expect(backlog_item.reload).to have_attributes(meeting_section: section, meeting:)
        expect(response.body).to include("meeting-sections-show-component-#{section.id}")
      end
    end
  end

  describe "moves from the move to section dialog" do
    let(:form_target) { "meeting-agenda-items-move-to-section-form-component" }

    def move_to_section(item, section_id, page_meeting: meeting)
      post move_to_section_project_meeting_agenda_item_path(project, page_meeting, item),
           params: { meeting_agenda_item: { meeting_section_id: section_id } },
           headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    it "appends the item to the end of the chosen section and morphs the agenda", :aggregate_failures do
      move_to_section(first_item, section_two.id)

      expect(response).to have_http_status(:ok)
      expect(item_ids(section_one)).to eq([second_item.id])
      expect(item_ids(section_two)).to eq([third_item.id, first_item.id])
      expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-list-component", method: "morph")
    end

    it "refuses a section deleted in the meantime with an error in the dialog form", :aggregate_failures do
      third_item.destroy!
      section_two.destroy!

      move_to_section(first_item, section_two.id)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response).to have_turbo_stream(action: "update", target: form_target) do |streams|
        expect(streams.first.to_html).to include(I18n.t(:error_meeting_section_not_found))
      end
      expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-list-component", method: "morph")
      expect(response.body).not_to include("meeting-sections-show-component-#{section_two.id}")
      expect(item_ids(section_one)).to eq([first_item.id, second_item.id])
    end

    it "refuses a move the service rejects with an error in the dialog form", :aggregate_failures do
      meeting.update_column(:state, Meeting.states[:closed])

      move_to_section(first_item, section_two.id)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response).to have_turbo_stream(action: "update", target: form_target) do |streams|
        expect(streams.first.to_html).to include(I18n.t(:text_agenda_item_not_editable_anymore))
      end
      expect(first_item.reload.meeting_section).to eq(section_one)
    end

    it "closes the dialog when the item was deleted in the meantime", :aggregate_failures do
      first_item.destroy!

      move_to_section(first_item, section_two.id)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response).to have_turbo_stream(action: "closeDialog", target: "move-to-section-dialog")
      expect(response.body).to include(I18n.t(:error_agenda_item_not_found))
    end

    context "with a meeting series" do
      shared_let(:series) { create(:recurring_meeting, project:) }

      let(:template) { series.template }
      let(:meeting) { create(:recurring_meeting_occurrence, project:, recurring_meeting: series) }
      let(:backlog_item) { create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog) }

      it "moves a series backlog item into a section of the occurrence", :aggregate_failures do
        move_to_section(backlog_item, section_two.id)

        expect(response).to have_http_status(:ok)
        expect(backlog_item.reload).to have_attributes(meeting_section: section_two, meeting:)
        expect(item_ids(section_two)).to eq([third_item.id, backlog_item.id])
      end

      it "refuses a section of another occurrence", :aggregate_failures do
        other_occurrence = create(:recurring_meeting_occurrence, project:, recurring_meeting: series,
                                                                 start_time: meeting.start_time + 1.week)
        other_section = create(:meeting_section, meeting: other_occurrence)

        move_to_section(backlog_item, other_section.id)

        expect(response).to have_http_status(:unprocessable_content)
        expect(backlog_item.reload.meeting_section).to eq(template.backlog)
      end
    end
  end
end
