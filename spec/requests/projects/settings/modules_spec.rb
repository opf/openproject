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

RSpec.describe "Project module toggles", :skip_csrf, type: :rails_request do
  let(:project) { create(:project, enabled_module_names: %w[work_package_tracking]) }
  let(:user) { create(:user, member_with_permissions: { project => %i[select_project_modules] }) }
  let(:headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

  # Parsed as HTML4 because the HTML5 parser hides the content of the turbo streams' templates.
  let(:response_page) { Capybara.string(Nokogiri::HTML4(response.body)) } # rubocop:disable Rails/ResponseParsedBody

  before { login_as user }

  def toggle(name, value)
    post toggle_project_settings_modules_path(project, name:), params: { value: }, headers:
  end

  def toggle_button(name, pressed:)
    response_page.find("[data-test-selector='toggle-project-module-#{name}'] button[aria-pressed='#{pressed}']",
                       visible: :all)
  end

  context "when the toggle is rejected" do
    before do
      allow(Projects::EnabledModulesContract).to receive(:new).and_wrap_original do |original, *args, **kwargs|
        original.call(*args, **kwargs).tap do |contract|
          allow(contract).to receive(:validate) do
            contract.errors.add(:base, "Toggling failed")
            false
          end
        end
      end
    end

    it "responds with success, so that the toggle switch renders the streams" do
      toggle("activity", "1")

      expect(response).to have_http_status(:ok)
    end

    it "shows the error" do
      toggle("activity", "1")

      expect(response_page).to have_text("Toggling failed")
    end

    it "renders the persisted state of the module" do
      toggle("activity", "1")

      expect(project.reload).not_to be_module_enabled("activity")
      expect(toggle_button("activity", pressed: false)).to be_present
    end
  end
end
