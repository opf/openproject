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

RSpec.describe "Work Package group by datetime field", :js do
  let(:user) do
    create(:admin, preferences: { time_zone: "Europe/Berlin", date_format: "%d.%m.%Y", time_format: "%H:%M" })
  end

  let(:type) { create(:type) }
  let(:project) { create(:project, types: [type]) }
  let(:custom_field) { create(:wp_custom_field, :datetime, :is_for_all, name: "Kickoff", types: [type]) }

  let(:wp_table) { Pages::WorkPackagesTable.new(project) }
  let(:group_by) { Components::WorkPackages::GroupBy.new }

  let!(:work_packages) do
    [nil, "2026-12-03T08:00:00Z", "2026-12-03T18:30:00Z", "2026-12-03T18:30:00Z"].map do |value|
      create(:work_package, project:, type:, custom_values: value ? { custom_field.id => value } : {})
    end
  end

  before do
    login_as(user)
  end

  it "groups the work packages by point in time, shown in the personal format and time zone" do
    wp_table.visit!
    wp_table.expect_work_package_listed(*work_packages)

    group_by.enable_via_menu "Kickoff"
    loading_indicator_saveguard

    group_by.expect_number_of_groups 3
    group_by.expect_grouped_by_value "-", 1
    group_by.expect_grouped_by_value "03.12.2026 09:00", 1
    group_by.expect_grouped_by_value "03.12.2026 19:30", 2
  end
end
