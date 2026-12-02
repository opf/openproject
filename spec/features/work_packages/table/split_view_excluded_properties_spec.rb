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

RSpec.describe "Work package table split view with properties excluded from the table", :js do
  let(:project) { create(:project) }
  let(:user) do
    create(:user,
           member_with_permissions: { project => %i[view_work_packages edit_work_packages save_queries] })
  end

  let!(:work_package) { create(:work_package, project:, subject: "Alpha", description: "The full description") }
  let!(:other_work_package) { create(:work_package, project:, subject: "Bravo") }
  let(:query) { create(:query, user:, project:, column_names: %w[id subject]) }

  let(:wp_table) { Pages::WorkPackagesTable.new(project) }

  before do
    login_as(user)
    wp_table.visit_query(query)
    wp_table.expect_work_package_listed(work_package, other_work_package)
  end

  it "shows the description in the split view, also after the table reloaded" do
    split_view = wp_table.open_split_view(work_package)
    split_view.expect_attributes description: "The full description"

    hold_requests("/api/v3/queries/#{query.id}") do |held|
      wp_table.edit_field(other_work_package, :subject).update("Bravo renamed")
      wp_table.expect_toast(message: "Successful update.")

      reload = held.pop(timeout: 10)
      expect(reload).not_to be_nil
      expect(CGI.unescape(reload.url)).to include("exclude=results/elements/@formattable")
      reload.continue
    end
    wait_for_network_idle

    split_view.expect_attributes description: "The full description"
  end
end
