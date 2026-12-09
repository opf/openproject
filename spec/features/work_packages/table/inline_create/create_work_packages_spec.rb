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

RSpec.describe "inline create work package", :js do
  let(:type) { create(:type) }
  let(:types) { [type] }

  let(:permissions) { %i(view_work_packages add_work_packages edit_work_packages) }
  let(:role) { create(:project_role, permissions:) }
  let(:user) do
    create(:user, member_with_roles: { project => role })
  end
  let(:status) { create(:default_status) }
  let(:workflow) do
    create(:workflow,
           type_id: type.id,
           old_status: status,
           new_status: create(:status),
           role:)
  end

  let!(:project) { create(:project, public: true, types:) }
  let!(:existing_wp) { create(:work_package, project:) }
  let!(:priority) { create(:priority, is_default: true) }
  let(:filters) { Components::WorkPackages::Filters.new }

  before do
    workflow
    login_as user
  end

  shared_examples "inline create work package" do
    context "when user may create work packages" do
      it "allows to create work packages" do
        wp_table.expect_work_package_listed(existing_wp)

        wp_table.click_inline_create
        expect(page).to have_css(".wp--row", count: 2)
        expect(page).to have_css(".wp-inline-create-row")
        expect(page).to have_focus_on("#wp-new-inline-edit--field-subject")

        # Expect subject to be activated
        subject_field = wp_table.edit_field(nil, :subject)
        subject_field.expect_active!
        subject_field.set_value "Some subject"

        wait_for_request(%r{/queries/default\?}) do
          subject_field.save!

          # Callback for adjustments
          callback.call

          wp_table.expect_toast(
            message: "Successful creation."
          )
        end

        # Expect new create row to exist
        expect(page).to have_css(".wp--row", count: 2)
        expect(page).to have_button(exact_text: "Create new work package")

        created = WorkPackage.find_by!(subject: "Some subject")
        expect(page).to have_button("Create new work package", focused: true)
        wp_table.press_keys(%i[shift tab])
        wp_table.expect_focus_on_row(created)

        wp_table.click_inline_create

        subject_field = wp_table.edit_field(nil, :subject)
        subject_field.expect_active!
        subject_field.set_value "Another subject"

        wait_for_request(%r{/queries/default\?}) do
          subject_field.save!

          # Callback for adjustments
          callback.call
        end

        expect(page).to have_css(".wp--row .subject", text: "Some subject")
        expect(page).to have_css(".wp--row .subject", text: "Another subject")

        # safeguards
        wp_table.dismiss_toaster!
        wp_table.expect_no_toaster(
          message: "Successful update."
        )

        # Expect no inline create open
        expect(page).to have_no_css(".wp-inline-create-row")
      end

      it "keeps focus on the invalid editor and returns cancel to Create" do
        wp_table.expect_work_package_listed(existing_wp)

        wp_table.click_inline_create
        subject_field = wp_table.edit_field(nil, :subject)
        subject_field.expect_active!
        subject_field.set_value ""
        subject_field.save!

        wp_table.expect_toast(type: :error, message: "Subject can't be blank.")
        subject_field.expect_error
        expect(page).to have_focus_on("#wp-new-inline-edit--field-subject")

        subject_field.cancel_by_escape

        expect(page).to have_no_css(".wp-inline-create-row")
        expect(page).to have_button("Create new work package", focused: true)
      end

      it "focuses the Subject field again when reopened after cancelling" do
        wp_table.expect_work_package_listed(existing_wp)

        wp_table.click_inline_create
        wp_table.edit_field(nil, :subject).expect_active!
        within(".wp-inline-create-row") { click_on accessible_name: "Cancel" }
        expect(page).to have_no_css(".wp-inline-create-row")

        wp_table.click_inline_create

        wp_table.edit_field(nil, :subject).expect_active!
        expect(page).to have_focus_on("#wp-new-inline-edit--field-subject")
      end

      it "closes an inline-create dropdown with the first Escape" do
        wp_table.expect_work_package_listed(existing_wp)

        wp_table.click_inline_create
        type_field = wp_table.edit_field(nil, :type)
        type_field.activate!
        type_field.openSelectField
        expect(page).to have_css(".ng-dropdown-panel")

        wp_table.press_keys(:escape)
        expect(page).to have_no_css(".ng-dropdown-panel")
        expect(page).to have_css(".wp-inline-create-row")
        type_field.expect_active!

        wp_table.press_keys(:escape)
        expect(page).to have_no_css(".wp-inline-create-row")
        expect(page).to have_button("Create new work package", focused: true)
      end
    end

    context "when user may not create work packages" do
      let(:permissions) { [:view_work_packages] }

      it "renders the work package, but no create row" do
        wp_table.expect_work_package_listed(existing_wp)
        expect(page).to have_no_button(exact_text: "Create new work package")
      end
    end

    context "when having filtered by custom field and switching to that type" do
      let(:cf_list) do
        create(:list_wp_custom_field, is_for_all: true, is_filter: true)
      end
      let(:cf_accessor_frontend) { cf_list.attribute_name(:camel_case) }
      let(:types) { [type, cf_type] }
      let(:type) { create(:type_task) }
      let(:cf_type) { create(:type, custom_fields: [cf_list]) }
      let(:columns) { Components::WorkPackages::Columns.new }

      it "applies the filter value for the custom field" do
        wp_table.visit!
        filters.open
        filters.add_filter_by cf_list.name, "is (OR)", cf_list.top_level_items.second.label, cf_accessor_frontend

        columns.open_modal
        columns.add(cf_list.name, save_changes: true)

        wp_table.click_inline_create

        callback.call
        wp_table.expect_toast(type: :error, message: "Subject can't be blank.") unless wp_table.project

        type_field = wp_table.edit_field(nil, :type)
        type_field.activate!
        type_field.set_select_field_value cf_type.name

        wp_table.expect_toast(
          type: :error,
          message: "Subject can't be blank."
        )

        subject_field = wp_table.edit_field(nil, :subject)
        subject_field.expect_active!
        subject_field.set_value "Some subject"
        subject_field.save!

        wp_table.expect_toast(
          message: "Successful creation."
        )

        created_wp = WorkPackage.last

        cf_field = wp_table.edit_field(created_wp, cf_list.attribute_name(:camel_case))
        cf_field.expect_text(cf_list.top_level_items.second.label)
      end
    end
  end

  describe "global create" do
    let(:wp_table) { Pages::WorkPackagesTable.new }

    before do
      wp_table.visit!
    end

    it_behaves_like "inline create work package" do
      let(:callback) do
        -> {
          # Set project which will also select the type (first one in the selected project)
          project_field = wp_table.edit_field(nil, :project)
          project_field.expect_active!

          project_field.openSelectField
          project_field.set_value project.name
        }
      end
    end
  end

  describe "project context create" do
    let(:wp_table) { Pages::WorkPackagesTable.new(project) }

    before do
      wp_table.visit!
    end

    it_behaves_like "inline create work package" do
      let(:callback) do
        -> {}
      end
    end

    context "when the project has no work packages yet" do
      let!(:existing_wp) { nil }

      it "creates the first work package from the blankslate and hands focus to Create" do
        expect(page).to have_heading("No work packages to display.")

        wp_table.click_inline_create
        subject_field = wp_table.edit_field(nil, :subject)
        subject_field.expect_active!
        subject_field.set_value "First subject"
        wait_for_request(%r{/queries/default\?}) do
          subject_field.save!
          wp_table.expect_toast(message: "Successful creation.")
        end

        created = WorkPackage.find_by!(subject: "First subject")
        wp_table.expect_work_package_listed(created)
        expect(page).to have_no_heading("No work packages to display.")
        expect(page).to have_button("Create new work package", focused: true)
        wp_table.press_keys(%i[shift tab])
        wp_table.expect_focus_on_row(created)
      end

      it "brings the blankslate back when the new work package is filtered out" do
        filters.open
        filters.add_filter_by("Subject", "contains", ["nomatch"])
        expect(page).to have_heading("No work packages to display.")

        wp_table.click_inline_create
        subject_field = wp_table.edit_field(nil, :subject)
        subject_field.expect_active!
        subject_field.set_value "First subject"
        wait_for_request(%r{/queries/default\?}) do
          subject_field.save!
          wp_table.expect_toast(message: "Successful creation.")
        end

        expect(WorkPackage.where(subject: "First subject")).to exist
        expect(page).to have_heading("No work packages to display.")
        expect(page).to have_button("Create new work package", focused: true)
      end
    end

    context "when user has permissions in other project" do
      let(:permissions) { [:view_work_packages] }

      let(:project2) { create(:project) }
      let(:role2) do
        create(:project_role,
               permissions: %i[view_work_packages
                               add_work_packages])
      end
      let!(:membership) do
        create(:member,
               user:,
               project: project2,
               roles: [role2])
      end

      it "renders the work packages, but no create" do
        wp_table.expect_work_package_listed(existing_wp)
        expect(page).to have_no_button(exact_text: "Create new work package")
        expect(page).to have_css(".add-work-package[aria-disabled='true']")
      end
    end
  end
end
