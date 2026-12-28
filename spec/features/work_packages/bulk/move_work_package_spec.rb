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
require "features/page_objects/notification"
require "support/components/autocompleter/ng_select_autocomplete_helpers"

RSpec.describe "Moving a work package through Rails view", :js do
  include Components::Autocompleter::NgSelectAutocompleteHelpers

  let(:dev_role) do
    create(:project_role,
           permissions: %i[view_work_packages add_work_packages])
  end
  let(:mover_role) do
    create(:project_role,
           permissions: %i[view_work_packages move_work_packages manage_subtasks add_work_packages])
  end
  let(:dev) do
    create(:user,
           firstname: "Dev",
           lastname: "Guy",
           member_with_roles: { project => dev_role })
  end
  let(:mover) do
    create(:admin,
           firstname: "Manager",
           lastname: "Guy",
           member_with_roles: { project => mover_role })
  end

  let(:type) { create(:type, name: "Bug") }
  let(:type2) { create(:type, name: "Risk") }

  let!(:project) { create(:project, name: "Source", types: [type, type2]) }
  let!(:project2) { create(:project, name: "Target", types: [type, type2]) }

  let(:work_package) do
    create(:work_package,
           author: dev,
           project:,
           type:,
           status:)
  end
  let(:work_package2) do
    create(:work_package,
           author: dev,
           project:,
           type:,
           status: work_package2_status)
  end
  let(:status) { create(:status) }
  let(:work_package2_status) { status }

  let(:wp_table) { Pages::WorkPackagesTable.new(project) }

  let(:context_menu) { Components::WorkPackages::ContextMenu.new }
  let(:current_user) { mover }
  let(:work_packages) { [work_package, work_package2] }

  before do
    work_packages
    login_as current_user
    wp_table.visit!
    expect_angular_frontend_initialized
  end

  describe "moving a work package and its children" do
    let(:work_packages) { [work_package, child_wp] }
    let(:child_wp) do
      create(:work_package,
             author: dev,
             parent: work_package,
             project:,
             type:,
             status:)
    end

    context "with permission" do
      let!(:version) { create(:version, project: project2) }

      before do
        raise "Child work package is in the wrong project" unless child_wp.project_id == project.id

        context_menu.open_for work_package
        context_menu.choose "Move to another project"

        move_dialog = Components::WorkPackages::MoveDialog.new
        move_dialog.expect_open
        move_dialog.continue_with_descendants

        # On work packages move page
        find_by_id("new_project_id")
        project_autocompleter = -> { page.find_test_selector("new_project_id") }
        wait_for_turbo_stream(wait: 20) do
          select_autocomplete project_autocompleter,
                              query: "Target",
                              select_text: "Target",
                              results_selector: "body"
        end
        expect_current_autocompleter_value(project_autocompleter, "Target")
      end

      context "when the limit to move in the frontend is 1",
              with_settings: { work_packages_bulk_request_limit: 1 } do
        it "copies them in the background and shows a status page" do
          click_on "Move and follow"
          wait_for_reload

          expect(page).to have_text("The job has been queued and will be processed shortly.", wait: 10)

          perform_enqueued_jobs

          work_package.reload
          expect(work_package.project_id).to eq(project2.id)

          # Page displays the background job status dialog, then the job
          # finishes and the dialog updates to "Successful update." with a
          # redirect link. After 2 seconds it automatically clicks the link
          # which navigates to /work_packages/:id which finally redirects to
          # /projects/:project_identifier/work_packages/:id/activity
          #
          # The following lines wait for this job status dialog to be discarded.
          expect(page).to have_text "Successful update."
          # Clicking the link directly to save the 2 seconds of auto-click
          click_on(I18n.t("job_status_dialog.redirect_link"))

          expect(page).to have_current_path "/projects/#{project2.identifier}/work_packages/#{work_package.display_id}/activity"
          page.find_by_id("projects-menu", text: "Target")
        end
      end

      it "moves parent and child wp to a new project" do
        click_on "Move and follow"
        wait_for_reload
        page.find(".inline-edit--container.subject", text: work_package.subject)
        page.find_by_id("projects-menu", text: "Target")

        # Should move its children
        child_wp.reload
        expect(child_wp.project_id).to eq(project2.id)
      end

      it "sets the observed-in version on move" do
        select version.name, from: "observed_in_version_ids"

        click_on "Move and follow"
        wait_for_reload

        page.find(".inline-edit--container.subject", text: work_package.subject)

        work_package.reload
        expect(work_package.observed_in_versions).to contain_exactly(version)
      end

      context "when the target project does not have the type" do
        let!(:project2) { create(:project, name: "Target", types: [type2]) }

        it "does not move the work package" do
          click_on "Move and follow"
          wait_for_reload

          expect_flash type: :error, message: I18n.t(:"work_packages.bulk.none_could_be_saved", total: 1)

          # Should NOT have moved
          child_wp.reload
          work_package.reload
          expect(work_package.project_id).to eq(project.id)
          expect(work_package.type_id).to eq(type.id)
          expect(child_wp.project_id).to eq(project.id)
          expect(child_wp.type_id).to eq(type.id)
        end
      end

      context "when the target project has a type with a required field" do
        let(:required_cf) { create(:integer_wp_custom_field, is_required: true) }
        let(:type2) { create(:type, name: "Risk", custom_fields: [required_cf]) }
        let!(:project2) { create(:project, name: "Target", types: [type2]) }

        it "does not moves the work package when the required field is missing" do
          wait_for_turbo_stream(wait: 20) { select "Risk", from: "Type" }
          expect(page).to have_field(required_cf.name)
          project_autocompleter = -> { find_test_selector("new_project_id") }
          expect_current_autocompleter_value(project_autocompleter, "Target")

          click_on "Move and follow"

          expect_flash type: :error, message: I18n.t(:"work_packages.bulk.none_could_be_saved", total: 1)
          child_wp.reload
          work_package.reload
          expect(work_package.project_id).to eq(project.id)
          expect(work_package.type_id).to eq(type.id)
          expect(child_wp.project_id).to eq(project.id)
          expect(child_wp.type_id).to eq(type.id)
        end
      end
    end

    context "without permission" do
      let(:current_user) { dev }

      it "does not allow to move" do
        context_menu.open_for work_package
        context_menu.expect_no_options "Move to another project"
      end
    end

    context "when the child is in a project the user may not move it from" do
      let(:other_project) { create(:project, name: "Other", types: [type]) }
      let(:viewer_role) { create(:project_role, permissions: %i[view_work_packages]) }
      # A regular (non-admin) user, so the missing move_work_packages permission on
      # other_project actually matters instead of being bypassed by admin rights.
      let(:mover) do
        create(:user,
               firstname: "Manager",
               lastname: "Guy",
               member_with_roles: { project => mover_role, project2 => mover_role, other_project => viewer_role })
      end
      let(:child_wp) do
        create(:work_package, author: dev, parent: work_package, project: other_project, type:, status:)
      end

      it "moves the parent but leaves the child behind in its own project" do
        context_menu.open_for work_package
        context_menu.choose "Move to another project"

        move_dialog = Components::WorkPackages::MoveDialog.new
        move_dialog.expect_open
        move_dialog.continue_with_descendants

        find_by_id("new_project_id")
        wait_for_turbo_stream(wait: 20) do
          select_autocomplete page.find_test_selector("new_project_id"),
                              query: "Target",
                              select_text: "Target",
                              results_selector: "body"
        end

        click_on "Move and follow"
        wait_for_reload

        expect(work_package.reload.project_id).to eq(project2.id)
        expect(child_wp.reload.project_id).to eq(other_project.id)
        expect(child_wp.reload.parent_id).to eq(work_package.id)
      end
    end
  end

  it "preserves move form values when refreshing after a project change", :js do
    notes_editor = Components::WysiwygEditor.new
    assignable_role = create(:project_role, permissions: %i[view_work_packages work_package_assigned])
    assignee = create(:user, member_with_roles: { project => assignable_role, project2 => assignable_role })
    new_status = create(:status, name: "Ready")
    priority = create(:priority, name: "High")
    required_cf = create(:integer_wp_custom_field,
                         name: "Risk score",
                         is_required: true)
    create(:workflow, type:, old_status: status, new_status:, role: mover_role)
    create(:workflow, type: type2, old_status: status, new_status:, role: mover_role)
    type2.default_variant.custom_field_ids |= [required_cf.id]

    visit new_move_work_packages_path(ids: work_packages.map(&:id))

    select type2.name, from: "Type"
    expect(page).to have_field(required_cf.name)
    select new_status.name, from: "Status"
    select priority.name, from: "Priority"
    select assignee.name, from: "Assignee"
    select "nobody", from: "Accountable"
    fill_in required_cf.name, with: "42"
    notes_editor.set_markdown "Keep this note"

    wait_for_turbo_stream do
      select_autocomplete page.find_test_selector("new_project_id"),
                          query: project2.name,
                          select_text: project2.name,
                          results_selector: "body"
    end

    expect(page).to have_select("Type", selected: type2.name)
    expect(page).to have_select("Status", selected: new_status.name)
    expect(page).to have_select("Priority", selected: priority.name)
    expect(page).to have_select("Assignee", selected: assignee.name)
    expect(page).to have_select("Accountable", selected: "nobody")
    expect(page).to have_field(required_cf.name, with: "42")
    notes_editor.expect_value "Keep this note"
  end

  describe "searching the target project by its identifier" do
    let(:target_project) { project2 }
    let(:control_project) { project }

    before do
      context_menu.open_for work_package
      context_menu.choose "Move to another project"
    end

    def search_project(query)
      search_autocomplete page.find_test_selector("new_project_id"),
                          query:,
                          results_selector: "body"
    end

    it_behaves_like "a project picker searchable by identifier"

    it "selects the project found by its identifier" do
      dropdown = search_project(target_project.identifier)

      wait_for_turbo_stream do
        dropdown.find(".ng-option", text: target_project.name).click
      end

      expect_current_autocompleter_value(page.find_test_selector("new_project_id"), target_project.name)
    end
  end

  describe "moving an unmovable (e.g. readonly status) and a movable work package", with_ee: %i[readonly_work_packages] do
    let(:work_packages) { [work_package, work_package2] }
    let(:work_package2_status) { create(:status, is_readonly: true) }

    before do
      loading_indicator_saveguard
      # Select all work packages
      wp_table.select_all_work_packages

      context_menu.open_for work_package2
      context_menu.choose "Bulk change of project"

      # On work packages move page
      select_autocomplete page.find_test_selector("new_project_id"),
                          query: project2.name,
                          select_text: project2.name,
                          results_selector: "body"

      move_path = page.current_path
      click_on "Move and follow"
      page.document.synchronize(30) do
        raise Capybara::ElementNotFound if page.current_path == move_path
      end
    end

    it "displays an error message explaining which work package could not be moved and why" do
      expect_flash(type: :error,
                   message: I18n.t("work_packages.bulk.could_not_be_saved"))
      expect_flash(type: :error,
                   message: "#{work_package2.display_id}: Project #{I18n.t('activerecord.errors.messages.error_readonly')}")

      expect_flash(type: :error, message:
        I18n.t("work_packages.bulk.x_out_of_y_could_be_saved",
               failing: 1,
               total: 2,
               success: 1))

      expect(work_package.reload.project_id).to eq(project2.id)
      expect(work_package2.reload.project_id).to eq(project.id)
    end
  end
end
