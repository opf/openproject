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

require "rails_helper"

RSpec.describe LdapAuthSources::RowComponent, type: :component do
  subject(:rendered_component) do
    render_inline(LdapAuthSources::TableComponent.new(rows: [ldap_auth_source]))
  end

  let(:ldap_auth_source) { create(:ldap_auth_source, name: "My LDAP", host: "ldap.example.org") }

  it "renders the name as link to the edit page" do
    expect(rendered_component).to have_link "My LDAP", href: "/admin/ldap_auth_sources/#{ldap_auth_source.id}/edit"
  end

  it "renders the host" do
    expect(rendered_component).to have_css(".host", text: "ldap.example.org")
  end

  it "offers testing the connection" do
    expect(rendered_component)
      .to have_link I18n.t(:button_test), href: "/admin/ldap_auth_sources/#{ldap_auth_source.id}/test_connection"
  end

  context "without users" do
    it "renders the user count and offers deletion" do
      expect(rendered_component).to have_css(".users", text: "0")
      expect(rendered_component).to have_link I18n.t(:button_delete), href: "/admin/ldap_auth_sources/#{ldap_auth_source.id}"
    end
  end

  context "with users" do
    before { create(:user, ldap_auth_source:) }

    it "renders the user count and does not offer deletion" do
      expect(rendered_component).to have_css(".users", text: "1")
      expect(rendered_component).to have_no_link I18n.t(:button_delete)
    end
  end

  context "when seeded from env" do
    before { allow(ldap_auth_source).to receive(:seeded_from_env?).and_return(true) }

    it "renders a labelled info icon" do
      expect(rendered_component)
        .to have_css("svg.octicon-info[aria-label='#{I18n.t(:label_seeded_from_env_warning)}']")
    end
  end

  context "when not seeded from env" do
    it "renders no info icon" do
      expect(rendered_component).not_to have_octicon :info
    end
  end
end
