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

RSpec.describe Settings::NewProjectSettingsForm, type: :forms do
  include ViewComponent::TestHelpers

  def render_form
    render_in_view_context(described_class) do |described_class|
      primer_form_with(url: "/foo") do |f|
        render(described_class.new(f))
      end
    end
  end

  before do
    render_form
  end

  describe "default project modules" do
    context "with a stored module that is no longer available",
            with_settings: { default_projects_modules: %w[backlogs] } do
      def render_form
        allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[board_view])
        super
      end

      it "does not explain its dependencies" do
        expect(page).to have_no_text "Backlogs requires"
      end
    end

    it "renders a check box per module" do
      expect(page).to have_field "Activity", type: :checkbox
    end

    context "without the module in the setting", with_settings: { default_projects_modules: %w[news] } do
      it "leaves the module unchecked" do
        expect(page).to have_field "Activity", checked: false
      end
    end

    context "with the module in the setting", with_settings: { default_projects_modules: %w[activity] } do
      it "checks the module" do
        expect(page).to have_field "Activity", checked: true
      end
    end

    context "with a selected module that depends on another",
            with_settings: { default_projects_modules: %w[backlogs board_view work_package_tracking] } do
      # A disabled check box is not submitted, which would drop the module from the setting
      # as soon as the module requiring it is unchecked.
      it "renders the dependency checked and submittable" do
        expect(page).to have_field "Boards", checked: true, disabled: false
      end

      it "explains which module requires it" do
        expect(page).to have_field(
          "Boards",
          accessible_description: "The module is active. It cannot be disabled because Backlogs requires it."
        )
      end
    end

    context "with several selected modules depending on the same one",
            with_settings: { default_projects_modules: %w[backlogs board_view work_package_tracking] } do
      it "phrases the explanation in the plural" do
        expect(page).to have_text "It cannot be disabled because Backlogs and Boards require it."
      end
    end

    context "when the setting is missing a module it depends on",
            with_settings: { default_projects_modules: %w[backlogs work_package_tracking] } do
      it "renders the dependency unchecked so the gap is visible" do
        expect(page).to have_field "Boards", checked: false
      end

      it "explains that saving will enable it" do
        expect(page).to have_field(
          "Boards",
          accessible_description: "Backlogs requires this module. It will be enabled when saving."
        )
      end
    end
  end
end
