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

RSpec.describe Query::Results, "grouping by a datetime custom field" do
  shared_let(:admin) { create(:admin) }

  let(:custom_field) { create(:wp_custom_field, :datetime) }
  let(:type) { create(:type_task, custom_fields: [custom_field]) }
  let(:project) { create(:project, types: [type]) }
  let(:query) do
    build(:query, user: admin, group_by: custom_field.column_name, show_hierarchies: false, project:).tap do |q|
      q.filters.clear
      q.sort_criteria = [[custom_field.column_name, "asc"]]
    end
  end
  let(:query_results) { described_class.new(query) }

  before do
    login_as(admin)

    create(:work_package, type:, project:, custom_values: { custom_field.id => "2026-12-03T08:00:00Z" })
    create(:work_package, type:, project:, custom_values: { custom_field.id => "2026-12-03T18:30:00Z" })
    create(:work_package, type:, project:, custom_values: { custom_field.id => "2026-12-03T18:30:00Z" })
    create(:work_package, type:, project:)
  end

  it "groups by the point in time" do
    expect(query_results.work_package_count_by_group.transform_keys { it&.iso8601 })
      .to eq(nil => 1, "2026-12-03T08:00:00Z" => 1, "2026-12-03T18:30:00Z" => 2)
  end
end
