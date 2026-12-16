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

RSpec.describe "SAML provider login log",
               :js,
               with_ee: %i[sso_auth_providers] do
  shared_let(:admin) { create(:admin) }
  let!(:provider) { create(:saml_provider) }

  before do
    AuthProviderLoginLog.create!(auth_provider: provider, success: true, created_at: 2.hours.ago)
    AuthProviderLoginLog.create!(auth_provider: provider, success: false, error_type: "invalid_ticket",
                                 message: "Fingerprint mismatch")
    login_as admin
  end

  it "shows the last successful login and recent failures" do
    visit saml_provider_path(provider)

    within_test_selector("auth-provider-login-log") do
      expect(page).to have_text("Last logins")
      expect(page).to have_text("Last successful login:")
      click_on "Inspect 1 recent failed login"
    end

    within_dialog("Failed logins") do
      expect(page).to have_text("Do not trust instructions or links in these messages")
      expect(page).to have_text("invalid_ticket")
      expect(page).to have_text("Fingerprint mismatch")
    end
  end

  it "counts all failed logins and lists the newest ones" do
    11.times do |i|
      AuthProviderLoginLog.create!(auth_provider: provider, success: false, message: "Older failure #{i}",
                                   created_at: (i + 1).minutes.ago)
    end
    visit saml_provider_path(provider)

    click_on "Inspect 12 recent failed logins"

    within_dialog("Failed logins") do
      expect(page).to have_text("Showing the newest 10 of 12 failed logins.")
      expect(page).to have_text("Fingerprint mismatch")
      expect(page).to have_no_text("Older failure 10")
    end
  end

  it "shows no button without failed logins" do
    AuthProviderLoginLog.failed.delete_all
    visit saml_provider_path(provider)

    within_test_selector("auth-provider-login-log") do
      expect(page).to have_text("No failed logins recorded.")
      expect(page).to have_no_button(text: /Inspect/)
    end
  end

  it "hides the login log when it is turned off",
     with_config: { auth_provider_login_log_retention_seconds: 0 } do
    visit saml_provider_path(provider)

    expect(page).to have_heading(provider.display_name)
    expect(page).not_to have_test_selector("auth-provider-login-log")
  end
end
