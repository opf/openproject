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

RSpec.describe WorkPackageWatchersTab::IndexComponent, type: :component do
  shared_let(:project) { create(:project) }
  shared_let(:work_package) { create(:work_package, project:) }
  shared_let(:watcher_user) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }
  shared_let(:watcher) { create(:watcher, watchable: work_package, user: watcher_user) }

  def render_component
    render_inline(described_class.new(work_package:))
    page
  end

  context "with full watcher permissions" do
    shared_let(:user) do
      create(:user,
             member_with_permissions: {
               project => %i[view_work_packages view_work_package_watchers add_work_package_watchers
                             delete_work_package_watchers]
             })
    end

    current_user { user }

    it "renders the current watchers" do
      render_component

      principal = JSON.parse(page.find("opce-principal")["data-principal"])
      expect(principal["name"]).to eq(watcher_user.name)
    end

    it "renders a button that opens the add watcher dialog" do
      render_component

      expect(page).to have_test_selector("op-add-watcher-dialog-trigger")
    end

    it "renders a remove button for each watcher" do
      render_component

      expect(page).to have_test_selector("op-watcher-row-#{watcher_user.id}-remove-button")
    end
  end

  context "without add/delete watcher permissions" do
    shared_let(:user) do
      create(:user,
             member_with_permissions: {
               project => %i[view_work_packages view_work_package_watchers]
             })
    end

    current_user { user }

    it "does not render the add watcher dialog trigger" do
      render_component

      expect(page).to have_no_test_selector("op-add-watcher-dialog-trigger")
    end

    it "does not render a remove button" do
      render_component

      expect(page).to have_no_test_selector("op-watcher-row-#{watcher_user.id}-remove-button")
    end
  end

  context "without view_work_package_watchers permission" do
    shared_let(:user) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }

    current_user { user }

    it "renders an error blankslate instead of the watcher list" do
      render_component

      expect(page).to have_test_selector("watchers-error-blankslate")
      expect(page).to have_text(I18n.t("work_package_watchers_tab.empty_state.not_allowed"))
      expect(page).to have_no_text(watcher_user.name)
    end
  end

  context "with no watchers" do
    shared_let(:user) do
      create(:user,
             member_with_permissions: {
               project => %i[view_work_packages view_work_package_watchers]
             })
    end

    current_user { user }

    before { watcher.destroy }

    it "renders the empty state" do
      expect(render_component).to have_text(I18n.t("work_package_watchers_tab.empty_state.title"))
    end
  end
end
