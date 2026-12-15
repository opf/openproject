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
require "rack/test"

RSpec.describe "API v3 Recurring Meeting resource", content_type: :json do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  shared_let(:project) { create(:project, enabled_module_names: %w[meetings]) }

  let(:permissions) { %i[view_meetings create_meetings edit_meetings delete_meetings] }
  let(:current_user) do
    create(:user, member_with_permissions: { project => permissions })
  end

  before do
    login_as current_user
  end

  describe "GET /api/v3/recurring_meetings" do
    let!(:recurring_meeting) { create(:recurring_meeting, project:, author: current_user) }
    let(:path) { api_v3_paths.recurring_meetings }

    before { get path }

    it "returns 200 and a collection" do
      expect(last_response).to have_http_status(:ok)

      expect(last_response.body)
        .to be_json_eql("Collection".to_json)
        .at_path("_type")
    end

    context "without view_meetings permission" do
      let(:permissions) { [] }

      it "returns an empty collection" do
        expect(last_response).to have_http_status(:ok)
        expect(last_response.body).to have_json_size(0).at_path("_embedded/elements")
      end
    end
  end

  describe "GET /api/v3/recurring_meetings/:id" do
    let(:recurring_meeting) { create(:recurring_meeting, project:, author: current_user) }
    let(:path) { api_v3_paths.recurring_meeting(recurring_meeting.id) }

    before { get path }

    it "returns 200 and the recurring meeting" do
      expect(last_response).to have_http_status(:ok)

      expect(last_response.body)
        .to be_json_eql("RecurringMeeting".to_json)
        .at_path("_type")

      expect(last_response.body)
        .to be_json_eql(recurring_meeting.id.to_json)
        .at_path("id")
    end

    it "includes occurrence links", :aggregate_failures do
      expect(last_response.body).to have_json_path("_links/occurrencesUpcoming/href")
      expect(last_response.body).to have_json_path("_links/occurrencesPast/href")
      expect(last_response.body).to have_json_path("_links/occurrencesCancelled/href")
      expect(last_response.body).to have_json_path("_links/occurrencesOpen/href")
      expect(last_response.body).to have_json_path("_links/template/href")
    end

    context "when the meeting is monthly by pattern" do
      let(:recurring_meeting) do
        create(:recurring_meeting,
               project:,
               author: current_user,
               frequency: "monthly_nth_weekday",
               monthly_ordinal: -1,
               monthly_weekday: "friday",
               interval: 2)
      end

      it "returns monthly recurrence fields" do
        expect(last_response.body).to be_json_eql(-1.to_json).at_path("monthlyOrdinal")
        expect(last_response.body).to be_json_eql("friday".to_json).at_path("monthlyWeekday")
        expect(last_response.body).to be_json_eql(2.to_json).at_path("interval")
      end
    end

    context "without view_meetings permission" do
      let(:permissions) { [] }

      it "returns 404" do
        expect(last_response).to have_http_status(:not_found)
      end
    end
  end

  describe "POST /api/v3/recurring_meetings" do
    let(:path) { api_v3_paths.recurring_meetings }
    let(:body) do
      {
        title: "Weekly Standup Series",
        frequency: "weekly",
        interval: 1,
        endAfter: "specific_date",
        endDate: 6.months.from_now.to_date.iso8601,
        startTime: (Date.tomorrow + 10.hours).iso8601,
        duration: "PT1H",
        location: "Room A",
        _links: {
          project: {
            href: api_v3_paths.project(project.id)
          }
        }
      }.to_json
    end

    subject(:response) { post path, body }

    it "responds with 201" do
      expect(response).to have_http_status(:created)
    end

    it "creates the recurring meeting with a template" do
      response
      rm = RecurringMeeting.find_by(title: "Weekly Standup Series")
      expect(rm).to be_present
      expect(rm.template).to be_present
      expect(rm.frequency).to eq("weekly")
    end

    it "returns the created recurring meeting" do
      expect(response.body)
        .to be_json_eql("RecurringMeeting".to_json)
        .at_path("_type")

      expect(response.body)
        .to be_json_eql("Weekly Standup Series".to_json)
        .at_path("title")
    end

    context "without create_meetings permission" do
      let(:permissions) { %i[view_meetings] }

      it "returns 403" do
        expect(response).to have_http_status(:forbidden)
      end
    end
  end

  describe "PATCH /api/v3/recurring_meetings/:id" do
    let(:recurring_meeting) { create(:recurring_meeting, project:, author: current_user) }
    let(:path) { api_v3_paths.recurring_meeting(recurring_meeting.id) }
    let(:body) do
      {
        title: "Updated Series Title"
      }.to_json
    end

    subject(:response) { patch path, body }

    it "responds with 200" do
      expect(response).to have_http_status(:ok)
    end

    it "updates the recurring meeting" do
      response
      expect(recurring_meeting.reload.title).to eq("Updated Series Title")
    end

    context "when moving to another project" do
      let(:other_project) { create(:project, enabled_module_names: %w[meetings]) }
      let(:current_user) do
        create(:user, member_with_permissions: { project => permissions, other_project => permissions })
      end
      let(:body) do
        {
          _links: {
            project: { href: api_v3_paths.project(other_project.id) }
          }
        }.to_json
      end

      it "rejects the project as read-only and keeps the series and its template in place" do
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body)
          .to be_json_eql("urn:openproject-org:api:v3:errors:PropertyIsReadOnly".to_json)
          .at_path("errorIdentifier")
        expect(recurring_meeting.reload.project).to eq(project)
        expect(recurring_meeting.template.project).to eq(project)
      end
    end

    context "without edit_meetings permission" do
      let(:permissions) { %i[view_meetings] }

      it "returns 403" do
        expect(response).to have_http_status(:forbidden)
      end
    end

    context "when attempting to change the author via _links.author" do
      let(:other_user) do
        create(:user, member_with_permissions: { project => %i[view_meetings] })
      end
      let(:body) do
        {
          _links: {
            author: { href: api_v3_paths.user(other_user.id) }
          }
        }.to_json
      end

      it "rejects the change with a readonly error and does not change the author" do
        expect(recurring_meeting.author).to eq(current_user)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body)
          .to be_json_eql("urn:openproject-org:api:v3:errors:PropertyIsReadOnly".to_json)
          .at_path("errorIdentifier")
        expect(recurring_meeting.reload.author).to eq(current_user)
      end
    end
  end

  describe "DELETE /api/v3/recurring_meetings/:id" do
    let(:recurring_meeting) { create(:recurring_meeting, project:, author: current_user) }
    let(:path) { api_v3_paths.recurring_meeting(recurring_meeting.id) }

    before { delete path }

    subject { last_response }

    context "with required permissions" do
      it "responds with 204" do
        expect(subject.status).to eq 204
      end

      it "deletes the recurring meeting" do
        expect(RecurringMeeting).not_to exist(recurring_meeting.id)
      end
    end

    context "without permission" do
      let(:permissions) { %i[view_meetings] }

      it_behaves_like "unauthorized access"
    end
  end

  describe "POST /api/v3/recurring_meetings/:id/end" do
    let(:recurring_meeting) do
      create(:recurring_meeting, project:, author: current_user, start_time: 1.week.ago)
    end
    let(:path) { "#{api_v3_paths.recurring_meeting(recurring_meeting.id)}/end" }

    subject(:response) { post path }

    context "with required permissions" do
      it "responds with 200 and the updated series" do
        expect(response).to have_http_status(:ok)
        expect(response.body).to be_json_eql("RecurringMeeting".to_json).at_path("_type")
      end

      it "ends the series" do
        response
        expect(recurring_meeting.reload.end_date).to eq(Time.zone.yesterday)
      end
    end

    context "with notifications enabled" do
      let(:invited_user) do
        create(:user, member_with_permissions: { project => %i[view_meetings] })
      end

      before do
        recurring_meeting.template.update!(notify: true)
        create(:meeting_participant, meeting: recurring_meeting.template, user: invited_user, invited: true)
        ActionMailer::Base.deliveries.clear
      end

      it "notifies the participants that the series has ended" do
        perform_enqueued_jobs { response }

        expect(last_response).to have_http_status(:ok)
        expect(ActionMailer::Base.deliveries.flat_map(&:to)).to include(invited_user.mail)
      end

      context "with an instantiated upcoming occurrence" do
        let!(:upcoming_occurrence) do
          create(:recurring_meeting_occurrence, recurring_meeting:, start_time: recurring_meeting.start_time + 2.weeks)
        end

        before do
          create(:meeting_participant, meeting: upcoming_occurrence, user: invited_user, invited: true)
        end

        it "cancels the occurrence under its title" do
          perform_enqueued_jobs { response }

          expect(ActionMailer::Base.deliveries.map(&:subject))
            .to include(a_string_including(I18n.t("meeting.email.cancelled.header", title: upcoming_occurrence.title)))
        end
      end
    end

    context "without edit_meetings permission" do
      let(:permissions) { %i[view_meetings] }

      before { response }

      it_behaves_like "unauthorized access"
    end
  end

  describe "POST /api/v3/recurring_meetings/:id/template_completed" do
    let(:recurring_meeting) { create(:recurring_meeting, project:, author: current_user) }
    let(:path) { "#{api_v3_paths.recurring_meeting(recurring_meeting.id)}/template_completed" }
    let(:invited_user) do
      create(:user, member_with_permissions: { project => %i[view_meetings] })
    end

    before do
      create(:meeting_participant, meeting: recurring_meeting.template, user: invited_user, invited: true)
      ActionMailer::Base.deliveries.clear
    end

    subject(:response) { post path, { notify: true }.to_json }

    context "with required permissions" do
      it "responds with 200 and initiates the first occurrence" do
        first_occurrence = recurring_meeting.next_occurrence

        perform_enqueued_jobs { response }

        expect(last_response).to have_http_status(:ok)
        expect(last_response.body).to be_json_eql("RecurringMeeting".to_json).at_path("_type")

        occurrence = recurring_meeting.meetings.not_templated
                                      .find_by(recurrence_start_time: first_occurrence)
        expect(occurrence).to be_present
        expect(occurrence).to be_open
        expect(occurrence.start_time).to eq(first_occurrence)
        expect(occurrence.title).to eq(recurring_meeting.template.title)
      end

      it "sends series invitations to the template participants when notify: true" do
        perform_enqueued_jobs { response }

        expect(ActionMailer::Base.deliveries.flat_map(&:to)).to include(invited_user.mail)
      end

      it "does not send invitations when notify: false, but still initiates the first occurrence" do
        first_occurrence = recurring_meeting.next_occurrence

        perform_enqueued_jobs { post path, { notify: false }.to_json }

        expect(last_response).to have_http_status(:ok)
        expect(ActionMailer::Base.deliveries).to be_empty
        expect(recurring_meeting.meetings.not_templated.find_by(recurrence_start_time: first_occurrence)).to be_open
      end

      it "requires notify to be passed explicitly" do
        post path

        expect(last_response).to have_http_status(:bad_request)
      end
    end

    context "when the template has already been completed" do
      before do
        perform_enqueued_jobs { post path, { notify: true }.to_json }
        ActionMailer::Base.deliveries.clear
      end

      it "is rejected and does not re-send invitations" do
        perform_enqueued_jobs { post path, { notify: true }.to_json }

        expect(last_response).to have_http_status(:unprocessable_content)
        expect(ActionMailer::Base.deliveries).to be_empty
      end
    end

    context "when the first occurrence was cancelled after completion" do
      let!(:first_occurrence) do
        perform_enqueued_jobs { post path, { notify: true }.to_json }
        recurring_meeting.meetings.not_templated.first.tap { |m| m.update!(state: :cancelled) }
      end

      before { ActionMailer::Base.deliveries.clear }

      it "restores the occurrence without re-sending the series invitation" do
        allow(MeetingSeriesMailer).to receive(:invited).and_call_original

        perform_enqueued_jobs { post path, { notify: true }.to_json }

        expect(last_response).to have_http_status(:ok)
        expect(first_occurrence.reload).not_to be_cancelled
        expect(MeetingSeriesMailer).not_to have_received(:invited)
      end
    end

    context "without edit_meetings permission" do
      let(:permissions) { %i[view_meetings] }

      before { response }

      it_behaves_like "unauthorized access"
    end
  end
end
