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

RSpec.describe "Recurring meetings update",
               :skip_csrf,
               type: :rails_request do
  shared_let(:project) { create(:project, enabled_module_names: %i[meetings]) }
  shared_let(:user) do
    create(:user,
           preferences: { time_zone: "UTC" },
           member_with_permissions: { project => %i[view_meetings create_meetings edit_meetings] })
  end

  shared_let(:recurring_meeting) do
    create(:recurring_meeting,
           project:,
           author: user,
           start_time: Time.zone.today + 10.hours,
           frequency: "daily")
  end

  let(:base_params) do
    {
      title: "Updated series",
      location: "https://example.com/meet/updated",
      start_date: Date.current.to_s,
      start_time_hour: "13:00",
      duration: "1h",
      interval: "1",
      end_after: "specific_date",
      end_date: "2027-12-31"
    }
  end

  subject(:perform_request) do
    put project_recurring_meeting_path(project, recurring_meeting),
        params: { meeting: meeting_params },
        headers: { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" }
  end

  before do
    login_as(user)
  end

  shared_examples "re-renders the invalid form" do
    it "responds with a 400 turbo_stream instead of raising RespondToMismatchError" do
      expect { perform_request }.not_to change { recurring_meeting.reload.frequency }.from("daily")

      expect(response).to have_http_status(:bad_request)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
    end
  end

  context "when monthly_day_of_month is submitted without a monthly_day" do
    let(:meeting_params) do
      base_params.merge(frequency: "monthly_day_of_month", monthly_day: "")
    end

    include_examples "re-renders the invalid form"
  end

  context "when monthly_nth_weekday is submitted without a monthly_weekday" do
    let(:meeting_params) do
      base_params.merge(frequency: "monthly_nth_weekday", monthly_ordinal: "1", monthly_weekday: "")
    end

    include_examples "re-renders the invalid form"
  end
end
