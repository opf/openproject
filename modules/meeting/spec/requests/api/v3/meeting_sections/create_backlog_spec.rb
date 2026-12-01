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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"
require "rack/test"

RSpec.describe "API v3 Meeting Section create with backlog flag", content_type: :json do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  shared_let(:project) { create(:project, enabled_module_names: %w[meetings]) }
  shared_let(:meeting) { create(:meeting, project:) }

  let(:path) { api_v3_paths.meeting_sections }
  let(:body) do
    {
      title: "Injected",
      backlog: true,
      _links: {
        meeting: {
          href: api_v3_paths.meeting(meeting.id)
        }
      }
    }.to_json
  end

  before do
    login_as current_user
  end

  subject(:response) { post path, body }

  context "without the manage_agendas permission" do
    let(:current_user) { create(:user, member_with_permissions: { project => %i[view_meetings] }) }

    it "is forbidden and creates no section" do
      expect { response }.not_to change(MeetingSection, :count)

      expect(response).to have_http_status(:forbidden)
    end
  end

  context "with the manage_agendas permission" do
    let(:current_user) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }

    it "creates a regular section" do
      expect { response }.not_to change { MeetingSection.where(meeting:, backlog: true).count }

      expect(response).to have_http_status(:created)
      # rubocop:disable-next Rails/ResponseParsedBody
      expect(MeetingSection.find(JSON.parse(response.body)["id"])).not_to be_backlog
    end
  end
end
