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
require "support/edit_fields/edit_field"
require "features/page_objects/notification"

RSpec.describe "Category default assignee resolution", :js do
  shared_let(:status) { create(:status, is_default: true) }
  shared_let(:priority) { create(:priority, is_default: true) }
  shared_let(:type) { create(:type_task) }
  shared_let(:project) { create(:project, types: [type]) }
  shared_let(:assignable) { %i[view_work_packages work_package_assigned] }
  shared_let(:ann) { create(:user, firstname: "Ann", lastname: "Assignable", member_with_permissions: { project => assignable }) }
  shared_let(:ben) { create(:user, firstname: "Ben", lastname: "Assignable", member_with_permissions: { project => assignable }) }
  shared_let(:editor) do
    create(:user,
           member_with_permissions: { project => %i[view_work_packages add_work_packages edit_work_packages
                                                    work_package_assigned] })
  end
  shared_let(:ann_category) { create(:category, project:, name: "Backend", assigned_to: ann) }
  shared_let(:ben_category) { create(:category, project:, name: "Design", assigned_to: ben) }

  let(:dialog_title) { I18n.t("work_packages.category_assignee_conflict.title") }
  let(:toaster) { PageObjects::Notifications.new(page) }
  let(:create_page) { Pages::FullWorkPackageCreate.new(project:) }
  let(:work_package) do
    create(:work_package, project:, type:, assigned_to: ben).tap do |wp|
      wp.category_ids_replacements = [ben_category.id]
      wp.save!
    end
  end
  let(:wp_page) { Pages::FullWorkPackage.new(work_package) }

  before do
    create(:user_preference, user: editor, others: { warn_on_leaving_unsaved: false })
    login_as(editor)
  end

  def open_create_form
    create_page.visit!
    create_page.expect_fully_loaded
    create_page.subject_field.set("Categorized")
  end

  def open_work_package
    wp_page.visit!
    wp_page.ensure_page_loaded
  end

  context "with multiple categories",
          with_flag: { work_package_multiple_categories: true },
          with_settings: { work_package_multiple_categories: true } do
    it "keeps the assignee empty when chosen in the dialog listing every conflicting category" do
      open_create_form

      categories_field = create_page.edit_field(:categories)
      categories_field.openSelectField
      categories_field.set_value ann_category.name
      categories_field.set_value ben_category.name
      expect(page).to have_no_dialog

      create_page.subject_field.click

      within_dialog(dialog_title) do
        expect(page).to have_text(ann_category.name)
        expect(page).to have_text(ben_category.name)
        choose I18n.t("work_packages.category_assignee_conflict.keep_empty")
        click_button I18n.t(:button_apply)
      end

      categories_field.unset_value(ben_category.name, multi: true)
      expect(page).to have_no_dialog

      create_page.save!
      toaster.expect_success("Successful creation.")

      expect(WorkPackage.find_by!(subject: "Categorized")).to have_attributes(assigned_to: nil, categories: [ann_category])
    end

    it "assigns the chosen default assignee when adding a category with a different default assignee" do
      open_work_package

      field = wp_page.work_package_field(:categories)
      field.expect_state_text ben_category.name
      field.activate!
      field.set_value ann_category.name
      field.submit_by_dashboard

      within_dialog(dialog_title) do
        expect(page).to have_checked_field(I18n.t("work_packages.category_assignee_conflict.keep_assignee", name: ben.name))
        choose I18n.t("work_packages.category_assignee_conflict.assign_to")
        click_button I18n.t(:button_apply)
      end

      wp_page.expect_and_dismiss_toaster(message: "Successful update.")

      expect(work_package.reload).to have_attributes(assigned_to: ann, categories: contain_exactly(ben_category, ann_category))
    end
  end

  context "when creating from a table filtered by a category",
          with_flag: { work_package_multiple_categories: true },
          with_settings: { work_package_multiple_categories: true } do
    let(:wp_table) { Pages::WorkPackagesTable.new(project) }
    let(:split_create) { Pages::SplitWorkPackageCreate.new(project:) }
    let!(:query) do
      build(:query, project:, user: editor).tap do |query|
        query.filters.clear
        query.add_filter("type_id", "=", [type.id])
        query.add_filter("category_id", "=", [ann_category.id])
        query.column_names = %w[id subject type category assigned_to status]
        query.save!
      end
    end

    it "shows the default assignee of the prefilled category before saving" do
      wp_table.visit_query query
      wp_table.expect_no_work_package_listed

      split_create.click_create_wp_button(type)
      split_create.edit_field(:assignee).expect_state_text(ann.name)
      expect(page).to have_no_dialog

      split_create.edit_field(:subject).set_value("From filter")
      within ".work-packages--edit-actions" do
        click_button "Save"
      end
      toaster.expect_success("Successful creation.")

      expect(WorkPackage.find_by!(subject: "From filter")).to have_attributes(assigned_to: ann, categories: [ann_category])
    end
  end

  context "with a single category",
          with_flag: { work_package_multiple_categories: false },
          with_settings: { work_package_multiple_categories: false } do
    it "assigns the only default assignee on the create form without asking" do
      open_create_form

      category_field = create_page.edit_field(:category)
      category_field.openSelectField
      category_field.set_value ann_category.name

      create_page.edit_field(:assignee).expect_state_text(ann.name)
      expect(page).to have_no_dialog

      create_page.save!
      toaster.expect_success("Successful creation.")

      expect(WorkPackage.find_by!(subject: "Categorized")).to have_attributes(assigned_to: ann)
    end

    it "asks before saving an inline category change with a different default assignee" do
      open_work_package

      field = wp_page.work_package_field(:category)
      field.expect_state_text ben_category.name
      field.activate!
      field.set_value ann_category.name

      within_dialog(dialog_title) do
        choose I18n.t("work_packages.category_assignee_conflict.assign_to")
        click_button I18n.t(:button_apply)
      end

      wp_page.expect_and_dismiss_toaster(message: "Successful update.")

      expect(work_package.reload).to have_attributes(assigned_to: ann, category: ann_category)
    end
  end
end
