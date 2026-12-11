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

RSpec.describe Import::Jiras::Validators::ConnectionValidator, :webmock do
  include_context "with Jira connection stubs"

  subject(:report) { described_class.new(jira).call }

  let(:jira) { create(:jira, url:) }

  def stub_myself = stub_request(:get, "#{url}/rest/api/2/myself")

  context "with a working connection" do
    it "runs every group and passes" do
      expect(report.results.map(&:key)).to eq(%i[configuration server authorization])
      expect(report).to be_healthy
    end

    it "does not store the report" do
      expect(report).not_to be_persisted
    end
  end

  context "when the configuration is incomplete" do
    let(:jira) { build(:jira, url:, personal_access_token: nil) }

    it "stops before asking Jira" do
      expect(report.results.map(&:key)).to eq(%i[configuration])
      expect(myself_request).not_to have_been_requested
    end
  end

  context "when Jira cannot be reached" do
    before { stub_myself.to_raise(Errno::ECONNREFUSED) }

    it "stops before checking the authorization" do
      expect(report.results.map(&:key)).to eq(%i[configuration server])
      expect(permissions_request).not_to have_been_requested
    end
  end

  context "when the Jira version is not supported" do
    let(:server_info) { { "version" => "12.0.0" } }

    it "warns and still checks the authorization" do
      expect(report.results.map(&:key)).to eq(%i[configuration server authorization])
      expect(report).to have_attributes(warning?: true, unhealthy?: false)
    end
  end

  context "when Jira rejects the credentials" do
    before { stub_myself.to_return(status: 401) }

    it "reports the rejected credentials in the server group without asking for the permissions" do
      expect(report.group(:server)[:credentials_accepted].code).to eq(:unauthorized)
      expect(permissions_request).not_to have_been_requested
    end
  end

  context "when Jira refuses a user without application access" do
    before { stub_myself.to_return(status: 403, headers: { "X-AUSERNAME" => "jira_user" }) }

    it "reports the denied access in the server group without asking for the permissions" do
      expect(report.group(:server)[:credentials_accepted].code).to eq(:no_application_access)
      expect(permissions_request).not_to have_been_requested
    end
  end

  context "when Jira asks the user to solve a CAPTCHA" do
    let(:jira) { create(:jira, :with_basic_auth, url:) }

    before { stub_myself.to_return(status: 403, headers: { "X-Authentication-Denied-Reason" => "CAPTCHA_CHALLENGE" }) }

    it "reports the CAPTCHA in the server group without asking for the permissions" do
      expect(report.group(:server)[:credentials_accepted].code).to eq(:captcha_challenge)
      expect(permissions_request).not_to have_been_requested
    end
  end
end
