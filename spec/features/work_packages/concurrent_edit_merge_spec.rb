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

require "spec_helper"
require "features/page_objects/notification"
require "support/edit_fields/edit_field"

RSpec.describe "Concurrent edits of a work package", :js do
  let(:project) { create(:project_with_types, public: true) }
  let(:work_package) { create(:work_package, project:, subject: "Original subject", estimated_hours: 1) }
  let(:user) { create(:admin) }
  let(:other_user) { create(:admin) }
  let(:work_package_page) { Pages::PrimerizedSplitWorkPackage.new(work_package, project) }
  let(:subject_field) { work_package_page.edit_field(:subject) }

  def change_by_other_user(**attributes)
    WorkPackages::UpdateService
      .new(user: other_user, model: WorkPackage.find(work_package.id))
      .call(**attributes)
      .tap { |result| expect(result).to be_success }
  end

  def edit_subject_while_other_user_changes(new_subject, **other_changes)
    subject_field.activate!
    # the form of the field is loaded at the original lock version
    wait_for_network_idle

    change_by_other_user(**other_changes)

    subject_field.set_value(new_subject)
    subject_field.submit_by_enter
  end

  before do
    login_as(user)

    work_package_page.visit!
    work_package_page.ensure_page_loaded
    subject_field.expect_state_text("Original subject")
  end

  context "with the concurrent edit merge", with_flag: { work_package_concurrent_edit_merge: true } do
    it "saves an edit of another attribute and shows both changes" do
      edit_subject_while_other_user_changes("My subject", estimated_hours: 5)

      work_package_page.expect_and_dismiss_toaster(message: "Successful update.")
      subject_field.expect_state_text("My subject")
      work_package_page.expect_no_conflict_error_banner

      work_package.reload
      expect(work_package.subject).to eq("My subject")
      expect(work_package.estimated_hours).to eq(5)
    end

    it "saves an edit started on a page that was already outdated" do
      change_by_other_user(estimated_hours: 5)

      subject_field.update("My subject")

      work_package_page.expect_and_dismiss_toaster(message: "Successful update.")
      work_package.reload
      expect(work_package.subject).to eq("My subject")
      expect(work_package.estimated_hours).to eq(5)
    end

    it "reports the conflict when both changed the same attribute" do
      edit_subject_while_other_user_changes("My subject", subject: "Their subject")

      work_package_page.expect_conflict_error_banner
      expect(work_package.reload.subject).to eq("Their subject")
    end
  end

  context "without the concurrent edit merge" do
    it "reports the conflict for an edit of another attribute" do
      edit_subject_while_other_user_changes("My subject", estimated_hours: 5)

      work_package_page.expect_conflict_error_banner
      expect(work_package.reload.subject).to eq("Original subject")
    end
  end
end
