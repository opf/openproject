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

# We decrease the notification polling interval because some portions of the JS code rely on something triggering
# the Angular change detection. This is usually done by the notification polling, but we don't want to wait
RSpec.describe "Admin lists project mappings for a storage",
               :js, :storage_server_helpers, :webmock, with_settings: { notifications_polling_interval: 1_000 } do
  shared_let(:admin) { create(:admin, preferences: { time_zone: "Etc/UTC" }) }
  shared_let(:non_admin) { create(:user) }

  shared_let(:project) { create(:project, name: "My active Project") }
  shared_let(:archived_project) { create(:project, active: false, name: "My archived Project") }
  shared_let(:storage) { create(:nextcloud_storage_with_complete_configuration, name: "My Nextcloud Storage") }
  shared_let(:project_storage) { create(:project_storage, project:, storage:, project_folder_mode: "automatic") }
  shared_let(:oauth_client_token) { create(:oauth_client_token, oauth_client: storage.oauth_client, user: admin) }

  shared_let(:remote_identity) do
    create(:remote_identity, auth_source: storage.oauth_client, integration: storage, user: admin, origin_user_id: "admin")
  end

  shared_let(:archived_project_project_storage) do
    create(:project_storage, project: archived_project, storage:, project_folder_mode: "inactive")
  end

  let(:project_storages_index_page) { Pages::Admin::Storages::ProjectStorages::Index.new }

  current_user { admin }

  def choose_manually_managed_folder
    choose "Existing folder with manually managed permissions"
    expect(page).to have_checked_field("storages_project_storage_project_folder_mode_manual")
  end

  context "with insufficient permissions" do
    it "is not accessible" do
      login_as(non_admin)
      visit admin_settings_storage_project_storages_path(storage)

      expect(page).to have_text("You are not authorized to access this page.")
    end
  end

  context "with sufficient permissions but an incomplete configured storage" do
    before do
      storage.update!(host: nil)
      login_as(admin)
      visit admin_settings_storage_project_storages_path(storage)
    end

    it "shows a warning instead of the button to add a project and the project list" do
      aggregate_failures("projects list and button are missing") do
        expect(page).to have_no_css("#project-table")
        expect(page).to have_no_text(project.name)
        expect(page).to have_no_button("Add projects")
      end

      aggregate_failures("a warning is shown") do
        expect(page).to have_text("Storage setup incomplete")
        expect(page).to have_text("Please, complete the setup")
      end
    end
  end

  context "with sufficient permissions and a completely configured storage" do
    before do
      login_as(admin)
      storage.update!(host: "https://example.com")

      visit admin_settings_storage_project_storages_path(storage)
    end

    it "renders a list of projects linked to the storage" do
      aggregate_failures "shows a correct breadcrumb menu" do
        within ".PageHeader-breadcrumbs" do
          expect(page).to have_link("Administration")
          expect(page).to have_link("Files")
          expect(page).to have_link("My Nextcloud Storage")
        end
      end

      aggregate_failures "shows tab navigation" do
        within_test_selector("storage_detail_header") do
          expect(page).to have_link("Details")
          expect(page).to have_link("Projects")
        end
      end

      aggregate_failures "shows the correct table headers" do
        within "#project-table" do
          expect(page)
            .to have_css("th", text: "NAME")
          expect(page)
            .to have_css("th", text: "PROJECT FOLDER TYPE")
        end
      end

      aggregate_failures "shows the correct project mappings including archived projects and their configured folder modes" do
        within "#project-table" do
          project_storages_index_page.within_the_table_row_containing(project.name) do
            expect(page).to have_text("Automatically managed")
          end
          project_storages_index_page.within_the_table_row_containing(archived_project.name) do
            expect(page).to have_text("No specific folder")
          end
        end
      end
    end

    it "links to the next storage page and shows the folder mode of its project", with_settings: { per_page_options: "1" } do
      next_page = find_link("Next")
      expect(URI(next_page[:href]).request_uri).to eq(admin_settings_storage_project_storages_path(storage, page: 2))
      first_id = find("#project-table tbody tr")[:id]
      next_page.click

      folder_modes = { "project-#{project.id}" => "Automatically managed",
                       "project-#{archived_project.id}" => "No specific folder" }
      second_id, mode = folder_modes.except(first_id).first
      expect(page).to have_css("#project-table tr##{second_id}", text: mode)
      expect(page).to have_no_css("#project-table tr##{first_id}")
    end

    it "shows an error in the dialog when no project is selected before adding" do
      create(:project)
      expect(page).to have_no_css("dialog")
      click_on "Add projects"

      page.within("dialog") do
        click_on "Add"

        wait_for { page }.to have_text("Please select a project.")
      end
    end

    it "allows linking a project to a storage" do
      project = create(:project)
      subproject = create(:project, parent: project)
      click_on "Add projects"

      within("dialog") do
        autocompleter = page.find(".op-project-autocompleter")
        autocompleter.fill_in with: project.name

        expect(page).to have_no_text(archived_project.name)

        find(".ng-option-label", text: project.name).click
        check "Include sub-projects"

        expect(page).to have_checked_field("storages_project_storage_project_folder_mode_automatic")

        click_on "Add"
      end

      expect(page).to have_text(project.name)
      expect(page).to have_text(subproject.name)

      aggregate_failures "pagination links maintain the correct url" do
        within ".op-pagination" do
          pagination_links = page.all("a.Page")
          expect(pagination_links.size).to be_positive

          pagination_links.each do |pagination_link|
            uri = URI.parse(pagination_link["href"])
            expect(uri.path).to eq(admin_settings_storage_project_storages_path(storage))
          end
        end
      end
    end

    it_behaves_like "a fill-in project autocompleter searchable by identifier" do
      let(:target_project) { create(:project, name: "Searched Storage Project", identifier: "searched-storage-project") }
      let(:control_project) { create(:project, name: "Unrelated Storage Project", identifier: "unrelated-storage-project") }

      before do
        click_on "Add projects"
      end
    end

    it "links to the delete page of a storage" do
      page.find_test_selector("storage-delete-button").click

      within_test_selector("op-storages--destroy-confirm-dialog") do
        expect(page).to have_text("Delete file storage")
        expect(page).to have_unchecked_field("I understand that this deletion cannot be reversed.")
        expect(page).to have_button("Delete permanently", disabled: true)
      end
    end

    describe "Linking a project to a storage with a manually managed folder" do
      context "when the user has granted OAuth access" do
        let(:location_picker) { Components::FilePickerDialog.new }

        before do
          stub_outbound_storage_files_request_for(storage:, remote_identity:)
        end

        it "allows linking a project to a storage" do
          project = create(:project)
          subproject = create(:project, parent: project)
          click_on "Add projects"

          within("dialog") do
            autocompleter = page.find(".op-project-autocompleter")
            autocompleter.fill_in with: project.name

            find(".ng-option-label", text: project.name).click
            check "Include sub-projects"

            expect(page)
              .to have_checked_field("storages_project_storage_project_folder_mode_automatic")

            choose_manually_managed_folder
            wait_for { page }.to have_text("No selected folder")
            click_on "Select folder"

            location_picker.expect_open
            using_wait_time(20) do
              location_picker.wait_for_folder_loaded
              location_picker.enter_folder("Folder1")
              location_picker.wait_for_folder_loaded
            end
            location_picker.confirm

            # Add storage
            expect(page).to have_text("Folder1")

            click_on "Add"
          end

          expect(page).to have_text(project.name)
          expect(page).to have_text(subproject.name)

          aggregate_failures "pagination links maintain the correct url" do
            project_storages_index_page.expect_page_sizes(model: storage)
          end
        end

        context "when the user does not select a folder" do
          it "shows an error message" do
            project = create(:project)
            click_on "Add projects"

            within("dialog") do
              autocompleter = page.find(".op-project-autocompleter")
              autocompleter.fill_in with: project.name

              find(".ng-option-label", text: project.name).click
              check "Include sub-projects"

              choose_manually_managed_folder
              wait_for { page }.to have_text("No selected folder")

              click_on "Add"

              expect(page).to have_text("Please select a folder.")
              expect(page)
                .to have_checked_field("storages_project_storage_project_folder_mode_manual")
              expect(page).to have_text("No selected folder")
            end
          end
        end
      end

      context "when the user has not granted oauth access" do
        it "show a storage login button" do
          OAuthClientToken.where(user: admin, oauth_client: storage.oauth_client).destroy_all

          click_on "Add projects"

          within("dialog") do
            wait_for { page }.to have_button("Nextcloud log in")

            expect(page).to have_text("Login to Nextcloud required")
            click_on("Nextcloud log in")

            wait_for { page }.to have_current_path(
              %r{/index.php/apps/oauth2/authorize\?client_id=.*&redirect_uri=.*&response_type=code&state=.*}
            )
          end
        end
      end
    end

    describe "Editing of a project storage" do
      let(:project_storage) { create(:project_storage, storage:) }

      before do
        project_storage

        login_as(admin)
        visit admin_settings_storage_project_storages_path(storage)
      end

      it "allows changing the project folder mode" do
        project = project_storage.project
        project_storages_index_page.click_menu_item_of("Edit project folder", project)

        page.within("dialog") do
          choose "No specific folder"
          click_on "Save"
        end

        project_storages_index_page.within_the_table_row_containing(project.name) do
          expect(page).to have_text("No specific folder")
        end

        aggregate_failures "pagination links maintain the correct url" do
          project_storages_index_page.expect_page_sizes(model: storage)
        end
      end

      context "when oauth access has not been granted and manual selection" do
        before do
          stub_outbound_storage_files_request_for(storage:, remote_identity:)
        end

        it "presents a storage login button to the user" do
          OAuthClientToken.where(user: admin, oauth_client: storage.oauth_client).destroy_all

          project_storages_index_page.click_menu_item_of("Edit project folder", project_storage.project)

          within("dialog") do
            choose_manually_managed_folder
            find("opce-storage-login-button[ng-version] button", visible: :visible, wait: 20).click
            wait_for { page }.to have_current_path(
              %r{/index.php/apps/oauth2/authorize\?client_id=.*&redirect_uri=.*&response_type=code&state=.*}
            )
          end
        end
      end

      context "with OneDrive with AMPF enabled" do
        let(:storage) { create(:one_drive_storage_configured, :as_automatically_managed) }
        let(:project_storage) { create(:project_storage, storage:) }

        it "does not show the edit option" do
          project_storage

          visit admin_settings_storage_project_storages_path(storage)
          project_storages_index_page.activate_menu_of(project_storage.project) do
            expect(page).to have_no_text("Edit project folder")
          end
        end
      end
    end

    describe "Removal of a project from a storage" do
      let(:success_delete_service) do
        Class.new do
          def initialize(user:, model:)
            @user = user
            @model = model
          end

          def call
            @model.destroy!
            ServiceResult.success
          end
        end
      end

      it "shows a warning dialog that can be aborted" do
        expect(page).to have_text(project.name)
        project_storages_index_page.click_menu_item_of("Remove project", project)

        page.within("dialog") do
          expect(page).to have_text("Are you sure you want to remove #{storage.name} from this project?")
          click_on "Cancel"
        end

        expect(page).to have_text(project.name)
      end

      it "is possible to remove the project after checking the confirmation checkbox in the dialog",
         with_settings: { per_page_options: "2,5" } do
        projects = create_list(:project, 4)
        projects.each { |project| create(:project_storage, storage:, project:) }

        current_page = 3
        visit admin_settings_storage_project_storages_path(storage, page: current_page)

        project = project_storages_index_page.project_in_first_row
        project_storages_index_page.click_menu_item_of("Remove project", project)

        # The original DeleteService would try to remove actual files from actual storages,
        # which is of course not possible in this test since no real storage is used.
        expect(Storages::ProjectStorages::DeleteService)
          .to receive(:new) # rubocop:disable RSpec/MessageSpies
          .and_wrap_original do |_original_method, *args, &_block|
            user, model = *args.first.values
            success_delete_service.new(user:, model:)
          end

        page.within("dialog") do
          expect(page).to have_button("Remove", disabled: true)
          Retryable.repeat_until_success do
            check "I understand that this removal cannot be reversed.", allow_label_click: true
            expect(page).to have_button("Remove", disabled: false) # ensure button is clickable
            click_on "Remove permanently"
          end
        end

        expect(page).to have_no_css("dialog")
        expect(page).to have_text("Successful deletion.")
        expect(page).to have_no_text(project.name)

        aggregate_failures "pagination links maintain the correct url" do
          project_storages_index_page.expect_page_links(model: storage, current_page:)
        end
      end
    end
  end
end
