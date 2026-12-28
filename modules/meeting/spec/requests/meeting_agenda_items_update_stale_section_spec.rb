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

RSpec.describe "Meeting agenda item update with a stale section",
               :skip_csrf,
               type: :rails_request do
  shared_let(:project) { create(:project, enabled_module_names: %w[meetings]) }
  shared_let(:editing_user) do
    create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] })
  end
  shared_let(:moving_user) do
    create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] })
  end

  shared_let(:meeting) { create(:meeting, project:) }
  shared_let(:section) { create(:meeting_section, meeting:, title: "Section") }
  shared_let(:other_section) { create(:meeting_section, meeting:, title: "Other section") }
  shared_let(:agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section: section, title: "Agenda item") }

  let(:form_state) { { meeting_section_id: section.id, lock_version: agenda_item.lock_version } }

  before do
    # The other user moves the item away and deletes the section the form was rendered with
    MeetingAgendaItems::UpdateService
      .new(user: moving_user, model: agenda_item)
      .call(meeting_section_id: other_section.id, lock_version: agenda_item.lock_version)
    MeetingSections::DeleteService.new(user: moving_user, model: section).call

    login_as editing_user
  end

  it "reports a conflict instead of raising, keeping the rejected draft marked as unsaved", :aggregate_failures do
    patch project_meeting_agenda_item_path(project, meeting, agenda_item),
          params: { meeting_agenda_item: form_state.merge(title: "Renamed") },
          headers: { "Accept" => "text/vnd.turbo-stream.html" }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("activerecord.errors.messages.error_conflict"))
    expect(agenda_item.reload.title).to eq("Agenda item")
    expect(agenda_item.meeting_section).to eq(other_section)
    expect(response.body).to include('value="Renamed"', 'data-meetings-unsaved-draft="true"')
  end
end
