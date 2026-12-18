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
require_module_spec_helper

RSpec.describe "Mail server health status", :skip_csrf, type: :rails_request, with_flag: { helpdesk: true } do
  let(:user) { create(:admin) }
  let(:mail_server) { create(:itsm_mail_server, :imap) }
  let(:results) do
    [
      HealthReport::Result.success(:name_resolved),
      HealthReport::Result.failure(:port_reachable, :connection_failed, { port: 993 }),
      HealthReport::Result.skipped(:password_login_offered)
    ]
  end
  let(:group) { HealthReport::ResultGroup.new(key: :imap_server, results:) }

  before do
    allow(ITSM::Adapters::Validators::ImapConnectionValidator).to receive(:call).and_return(group)
    login_as(user)
  end

  describe "GET the report" do
    it "offers to run the checks when there is no report yet" do
      get itsm_admin_mail_server_health_status_report_path(mail_server)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("IMAP health report", "No report available")
    end

    context "with a report" do
      before { ITSM::Adapters::Validators::ImapServerValidator.new(mail_server).call.save! }

      it "shows the results of the latest report" do
        get itsm_admin_mail_server_health_status_report_path(mail_server)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("IMAP server", "Server name resolved", "Port reachable",
                                         "The connection to port 993 was refused", "ERR_CONNECTION_FAILED")
      end

      it "downloads the report as text without credentials" do
        get itsm_admin_mail_server_health_status_report_path(mail_server, format: :txt)

        expect(response).to have_http_status(:ok)
        expect(response.headers["Content-Disposition"]).to include("attachment", "imap_health_report_")
        expect(YAML.safe_load(response.body)).to include(
          "mail_server" => { "name" => mail_server.name, "protocol" => "imap", "host" => "imap.example.com",
                             "port" => 993, "encryption" => "tls" }
        )
      end
    end

    it "responds with not found when downloading a missing report" do
      get itsm_admin_mail_server_health_status_report_path(mail_server, format: :txt)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST the report" do
    it "runs the checks, stores the report and shows it" do
      expect { post itsm_admin_mail_server_health_status_report_path(mail_server) }
        .to change { mail_server.health_reports.count }.by(1)

      expect(response).to redirect_to(itsm_admin_mail_server_health_status_report_path(mail_server))
    end

    context "for an SMTP server" do
      let(:mail_server) { create(:itsm_mail_server, :smtp) }
      let(:group) { HealthReport::ResultGroup.new(key: :smtp_server, results:) }

      before { allow(ITSM::Adapters::Validators::SmtpConnectionValidator).to receive(:call).and_return(group) }

      it "runs the SMTP checks" do
        post itsm_admin_mail_server_health_status_report_path(mail_server)

        expect(mail_server.health_reports.last.results.map(&:key)).to eq(["smtp_server"])
      end
    end
  end

  describe "POST from the side panel" do
    it "runs the checks and updates the server's side panel section" do
      post create_health_status_report_itsm_admin_mail_server_health_status_report_path(mail_server),
           headers: { "Accept" => Mime[:turbo_stream].to_s }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("itsm-admin-side-panel-health-status-component-#{mail_server.id}",
                                       "1 check failed")
    end
  end

  describe "the help desk settings page", with_settings: { helpdesk_enabled: true } do
    before { create(:itsm_mail_server, :smtp) }

    it "shows a health status section for each mail server" do
      mail_server
      get itsm_admin_settings_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("IMAP health status", "SMTP health status", "Run checks now")
    end
  end

  context "as a non-admin" do
    let(:user) { create(:user) }

    it "denies access" do
      post itsm_admin_mail_server_health_status_report_path(mail_server)

      expect(response).to have_http_status(:forbidden)
      expect(mail_server.health_reports).to be_empty
    end
  end
end
