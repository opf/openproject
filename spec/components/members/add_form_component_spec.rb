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

RSpec.describe Members::AddFormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:project) { build_stubbed(:project) }
  let(:manager_role) { build_stubbed(:project_role, name: "Manager") }
  let(:reader_role) { build_stubbed(:project_role, name: "Reader") }
  let(:user) { build_stubbed(:user) }
  let(:preview_link_selector) { "[data-test-selector='op-members--role-preview-link']" }

  current_user { user }

  before do
    mock_permissions_for(user) do |mock|
      mock.allow_in_project(*permissions, project:)
    end

    with_request_url "/projects/#{project.identifier}/members" do
      render_inline(described_class.new(project:, roles: [manager_role, reader_role]))
    end
  end

  context "when the user may manage members" do
    let(:permissions) { %i[view_members manage_members] }

    it "captions the dropdown with a trigger opening the dialog for the selected role" do
      expect(page).to have_css("#{preview_link_selector}[data-action='roles--permissions-preview#open']")
    end

    it "wires the dropdown and its field to the preview controller" do
      expect(page).to have_css(
        "[data-controller='roles--permissions-preview'] #member_role_ids[data-roles--permissions-preview-target='select']"
      )
    end

    it "offers every role of the dropdown to the permissions dialog" do
      expect(page.all("#member_role_ids option", visible: :all).pluck("data-permissions-dialog-path"))
        .to contain_exactly(role_permissions_dialog_path(manager_role), role_permissions_dialog_path(reader_role))
    end
  end

  context "when the user may only view members" do
    let(:permissions) { %i[view_members] }

    it "omits the preview link and the preview controller" do
      expect(page).to have_no_css(preview_link_selector)
      expect(page).to have_no_css("[data-controller='roles--permissions-preview']")
    end
  end
end
