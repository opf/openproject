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

RSpec.describe "Meeting section drops", :skip_csrf, type: :rails_request do
  shared_let(:project) { create(:project, enabled_module_names: %i[meetings]) }
  shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }

  let(:meeting) { create(:meeting, project:) }
  let!(:first_section) { create(:meeting_section, meeting:, title: "First") }
  let!(:second_section) { create(:meeting_section, meeting:, title: "Second") }
  let!(:third_section) { create(:meeting_section, meeting:, title: "Third") }

  current_user { user }

  def drop(section, params)
    put drop_project_meeting_section_path(project, meeting, section),
        params:, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def section_ids
    meeting.reload.sections.map(&:id)
  end

  it_behaves_like "a sortable list drop endpoint", list_id_scoped: false do
    let(:dragged_id) { first_section.id }
    let(:valid_drop_params) { { list_type: "meeting_section", list_id: "", prev_id: second_section.id.to_s } }

    def send_drop(params) = drop(first_section, params)

    def expect_unmoved
      expect(section_ids).to eq([first_section.id, second_section.id, third_section.id])
    end
  end

  it "moves a section after its anchor", :aggregate_failures do
    drop(first_section, { list_type: "meeting_section", list_id: "", prev_id: third_section.id.to_s })

    expect(response).to have_http_status(:ok)
    expect(section_ids).to eq([second_section.id, third_section.id, first_section.id])
  end

  it "morphs the agenda and the backlog, the agenda in canonical order", :aggregate_failures do
    drop(third_section, { list_type: "meeting_section", list_id: "", prev_id: "" })

    expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-list-component", method: "morph")
    expect(response).to have_turbo_stream(action: "update", target: "meeting-sections-backlogs-container-component",
                                          method: "morph")
    expect(response.body.index("meeting-sections-show-component-#{third_section.id}"))
      .to be < response.body.index("meeting-sections-show-component-#{first_section.id}")
  end

  it "refuses moving a section deleted in the meantime, streaming the agenda without it", :aggregate_failures do
    first_section.destroy!

    drop(first_section, { list_type: "meeting_section", list_id: "", prev_id: third_section.id.to_s })

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include(I18n.t(:error_meeting_section_not_found))
    expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-list-component", method: "morph")
    expect(response).to have_turbo_stream(action: "dispatchEvent") do |streams|
      expect(streams.pluck("event-name")).to eq([Meetings::ShowComponent::AGENDA_RECONCILED_EVENT])
    end
    expect(response.body).not_to include("meeting-sections-show-component-#{first_section.id}")
    expect(section_ids).to eq([second_section.id, third_section.id])
  end

  it "422s without mutation for the backlog as anchor", :aggregate_failures do
    drop(first_section, { list_type: "meeting_section", list_id: "", prev_id: meeting.backlog.id.to_s })

    expect(response).to have_http_status(:unprocessable_content)
    expect(section_ids).to eq([first_section.id, second_section.id, third_section.id])
  end

  it "422s without mutation for a section of another meeting as anchor", :aggregate_failures do
    other_section = create(:meeting_section, meeting: create(:meeting, project:))

    drop(first_section, { list_type: "meeting_section", list_id: "", prev_id: other_section.id.to_s })

    expect(response).to have_http_status(:unprocessable_content)
    expect(section_ids).to eq([first_section.id, second_section.id, third_section.id])
  end

  it "422s without mutation in a closed meeting, streaming the agenda and backlog without sortable data",
     :aggregate_failures do
    meeting.update_column(:state, Meeting.states[:closed])

    drop(first_section, { list_type: "meeting_section", list_id: "", prev_id: third_section.id.to_s })

    expect(response).to have_http_status(:unprocessable_content)
    expect(section_ids).to eq([first_section.id, second_section.id, third_section.id])
    expect(response).to have_turbo_stream(action: "update", target: "meeting-agenda-items-list-component", method: "morph")
    expect(response).to have_turbo_stream(action: "update", target: "meeting-sections-backlogs-container-component",
                                          method: "morph")
    expect(response.body).not_to include("sortable-lists--item")
    expect(response.body).to include(I18n.t(:text_meeting_not_editable_anymore))
  end

  it "is forbidden without the permission to manage agendas", :aggregate_failures do
    login_as create(:user, member_with_permissions: { project => %i[view_meetings] })

    drop(first_section, { list_type: "meeting_section", list_id: "", prev_id: third_section.id.to_s })

    expect(response).to have_http_status(:forbidden)
    expect(section_ids).to eq([first_section.id, second_section.id, third_section.id])
  end
end
