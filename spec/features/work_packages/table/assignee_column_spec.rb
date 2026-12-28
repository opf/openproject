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
require "features/work_packages/details/inplace_editor/shared_examples"

RSpec.describe "Work package table assignee column", :js do
  let(:project) { create(:project) }
  let(:permissions) { %i[view_work_packages edit_work_packages work_package_assigned] }
  let(:user) do
    create(:user, firstname: "Anna", lastname: "Assignee", member_with_permissions: { project => permissions })
  end
  let!(:other_user) do
    create(:user, firstname: "Otto", lastname: "Other", member_with_permissions: { project => permissions })
  end
  let!(:work_package) { create(:work_package, project:, assigned_to: user) }
  let(:wp_table) { Pages::WorkPackagesTable.new(project) }

  before do
    login_as(user)
    wp_table.visit!
    wp_table.expect_work_package_listed(work_package)
  end

  it_behaves_like "an autocomplete field closing its dropdown before cancelling", :assigned_to do
    let(:field) { wp_table.edit_field(work_package, :assignee) }
    let(:displayed_text) { user.name }
    let(:option_text) { other_user.name }
  end
end
