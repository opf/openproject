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

RSpec.describe "OpenID Connect provider login log",
               :js,
               with_ee: %i[sso_auth_providers] do
  let!(:provider) { create(:oidc_provider, slug: "keycloak") }
  let(:admin) { create(:admin) }
  let(:error_description) { "AADSTS7000222: The provided client secret keys are expired." }

  it "shows a generic error on login and the details to admins" do
    visit "/auth/keycloak/callback?#{{ error: 'invalid_client', error_description: }.to_query}"

    expect(page).to have_current_path(signin_path)
    expect(page).to have_text(I18n.t(:error_external_authentication_failed))
    expect(page).to have_no_text("AADSTS7000222")

    login_as admin
    visit openid_connect_provider_path(provider)

    within_test_selector("auth-provider-login-log") do
      expect(page).to have_text("Last logins")
      expect(page).to have_text("No successful login recorded.")
      expect(page).to have_no_text("AADSTS7000222")
      click_on "Inspect 1 recent failed login"
    end

    within_dialog("Failed logins") do
      expect(page).to have_text("Do not trust instructions or links in these messages")
      expect(page).to have_text("invalid_credentials")
      expect(page).to have_text("invalid_client | #{error_description}")
    end
  end
end
