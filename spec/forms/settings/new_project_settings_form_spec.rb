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

  let(:submitted) { nil }

  def render_form
    render_in_view_context(described_class, submitted) do |described_class, submitted|
      primer_form_with(scope: :settings, url: "/foo") do |f|
        render(described_class.new(f, submitted:))
      end
    end
  end

  def hidden_module_input(name)
    "input[type=hidden][name='settings[default_projects_modules][]'][value='#{name}']"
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
      it "locks the dependency and still submits it" do
        expect(page).to have_field "Boards", checked: true, disabled: true
        expect(page).to have_css hidden_module_input("board_view"), visible: :all
      end

      it "gives every hidden field its own id" do
        ids = page.all("input[type=hidden][name='settings[default_projects_modules][]']", visible: :all).pluck(:id)
        expect(ids).to eq(ids.uniq)
      end

      it "explains which module requires it" do
        expect(page).to have_field(
          "Boards",
          disabled: true,
          accessible_description: "The module is active. It cannot be disabled because Backlogs requires it."
        )
      end

      it "leaves the module requiring it editable" do
        expect(page).to have_field "Backlogs", checked: true, disabled: false
        expect(page).to have_no_css hidden_module_input("backlogs"), visible: :all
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
      it "locks the dependency as checked, so saving enables it" do
        expect(page).to have_field "Boards", checked: true, disabled: true
        expect(page).to have_css hidden_module_input("board_view"), visible: :all
      end
    end

    context "with submitted modules", with_settings: { default_projects_modules: %w[work_package_tracking] } do
      let(:submitted) { { "default_projects_modules" => %w[backlogs] } }

      it "locks the dependencies of the submitted modules rather than the stored ones" do
        expect(page).to have_field "Boards", checked: true, disabled: true
        expect(page).to have_field "Backlogs", checked: true, disabled: false
      end
    end

    context "with a submitted module that has no dependents selected",
            with_settings: { default_projects_modules: %w[backlogs board_view work_package_tracking] } do
      let(:submitted) { { "default_projects_modules" => %w[board_view] } }

      it "leaves it editable" do
        expect(page).to have_field "Boards", checked: true, disabled: false
        expect(page).to have_no_css hidden_module_input("board_view"), visible: :all
      end
    end

    context "with no submitted modules", with_settings: { default_projects_modules: %w[backlogs board_view] } do
      let(:submitted) { { "default_projects_public" => "0" } }

      it "unchecks and unlocks every module" do
        expect(page).to have_field "Boards", checked: false, disabled: false
        expect(page).to have_field "Backlogs", checked: false
      end
    end

    context "with submitted modules that are unknown or not available" do
      let(:submitted) { { "default_projects_modules" => %w[backlogs nonsense] } }

      def render_form
        allow(OpenProject::AccessControl).to receive(:disabled_project_modules).and_return(%i[board_view])
        super
      end

      it "locks nothing" do
        expect(page).to have_no_css "input[type=hidden][name='settings[default_projects_modules][]']", visible: :all
        expect(page).to have_field "Work packages", disabled: false
      end
    end

    it "refreshes the form when a module is toggled" do
      expect(page).to have_field "Activity" do |field|
        field["data-action"] == "change->refresh-on-form-changes#triggerTurboStream"
      end
    end
  end

  context "when the default modules are set by configuration",
          with_settings: { default_projects_modules: %w[backlogs board_view work_package_tracking] } do
    def render_form
      allow(Settings::Definition[:default_projects_modules]).to receive(:writable?).and_return(false)
      super
    end

    it "disables every module" do
      expect(page).to have_field "Activity", disabled: true
    end

    it "submits no module, as the setting cannot be changed" do
      expect(page).to have_no_css "input[type=hidden][name='settings[default_projects_modules][]']", visible: :all
    end
  end

  describe "other settings" do
    context "with a setting set by configuration that is not submitted",
            with_settings: { default_projects_public: true, new_project_user_role_id: nil } do
      let(:submitted) { { "default_projects_modules" => [] } }

      def render_form
        allow(Settings::Definition[:default_projects_public]).to receive(:writable?).and_return(false)
        super
      end

      it "renders the stored value" do
        expect(page).to have_checked_field "New projects are public by default", disabled: true
      end
    end

    context "with submitted values", with_settings: { default_projects_internal_comments: true } do
      let(:submitted) { { "default_projects_internal_comments" => "0", "default_projects_modules" => [] } }

      it "renders the submitted rather than the stored values" do
        expect(page).to have_unchecked_field "Enable internal comments for new projects by default"
      end
    end
  end
end
