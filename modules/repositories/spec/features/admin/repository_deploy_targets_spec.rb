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
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe "Admin repository deploy targets", :js, with_flag: { deploy_targets: true } do
  current_user { create(:admin) }

  let!(:provider) { create(:repository_github_provider, name: "Our GitHub") }

  it "adds a deploy target" do
    visit edit_admin_settings_repository_provider_path(provider)
    click_on "Deploy targets"
    expect(page).to have_text("No deploy targets yet")

    page.find_test_selector("repository-deploy-target-add-button").click
    fill_in "Name", with: "Production"
    fill_in "URL", with: "https://openproject.example.com/"
    fill_in "Repository", with: "owner/repository"
    click_on "Add"
    expect(page).to have_text("API key can't be blank")

    fill_in "API key", with: "secret-key"
    click_on "Add"

    within("#repository-deploy-targets-table") do
      expect(page).to have_text("Production")
      expect(page).to have_text("None yet")
    end
    expect(provider.deploy_targets.sole).to have_attributes(
      name: "Production", url: "https://openproject.example.com", repository: "owner/repository", api_key: "secret-key"
    )
  end

  it "deletes a deploy target" do
    create(:repository_deploy_target, provider:, name: "Production")
    visit admin_settings_repository_provider_deploy_targets_path(provider)

    page.find_test_selector("repository-deploy-target-delete-button").click
    within_test_selector("repository-deploy-target-destroy-dialog") do
      click_on "Delete"
    end

    expect(page).to have_text("No deploy targets yet")
    expect(provider.deploy_targets).to be_empty
  end
end
