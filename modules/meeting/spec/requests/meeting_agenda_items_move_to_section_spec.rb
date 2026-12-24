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

RSpec.describe "Moving a meeting agenda item to a section", :skip_csrf, type: :rails_request do
  shared_let(:project) { create(:project, enabled_module_names: %i[meetings]) }
  shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }

  let(:recurring_meeting) { create(:recurring_meeting, project:) }
  let(:template) { recurring_meeting.template }
  let(:occurrence) { create(:recurring_meeting_occurrence, project:, recurring_meeting:) }
  let(:occurrence_section) { create(:meeting_section, meeting: occurrence) }
  let(:attachment) { create(:attachment, container: template, author: user) }
  let(:backlog_item) do
    create(:meeting_agenda_item, meeting: template, meeting_section: template.backlog,
                                 notes: "![test](/api/v3/attachments/#{attachment.id}/content)")
  end

  current_user { user }

  it "moves a series backlog item into the occurrence, streaming its attachments", :aggregate_failures do
    post move_to_section_project_meeting_agenda_item_path(project, occurrence, backlog_item),
         params: { meeting_agenda_item: { meeting_section_id: occurrence_section.id } },
         headers: { "Accept" => "text/vnd.turbo-stream.html" }

    expect(response).to have_http_status(:ok)
    expect(backlog_item.reload.meeting_section).to eq(occurrence_section)
    expect(occurrence.attachments.count).to eq(1)
    expect(response).to have_turbo_stream(action: "update", target: "meetings-side-panel-attachments-component")
  end
end
