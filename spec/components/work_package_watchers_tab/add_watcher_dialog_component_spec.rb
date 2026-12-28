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

RSpec.describe WorkPackageWatchersTab::AddWatcherDialogComponent, type: :component do
  shared_let(:project) { create(:project) }
  shared_let(:work_package) { create(:work_package, project:) }
  shared_let(:user) { create(:admin) }

  current_user { user }

  def render_component
    render_inline(described_class.new(work_package:))
    page
  end

  it "renders the dialog with the add watcher form and a submit button bound to it" do
    render_component

    expect(page).to have_css("##{described_class::DIALOG_ID}")
    expect(page).to have_css("##{WorkPackageWatchersTab::AddWatcherFormComponent::FORM_ID}")
    expect(page).to have_test_selector("op-watchers-add-autocompleter")
    expect(page).to have_css("button[form='#{WorkPackageWatchersTab::AddWatcherFormComponent::FORM_ID}']",
                             text: "Add")
  end
end
