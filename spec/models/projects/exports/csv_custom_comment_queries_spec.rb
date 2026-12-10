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

RSpec.describe Projects::Exports::CSV, "queries for custom comment columns" do
  shared_let(:comment_fields) { create_list(:string_project_custom_field, 3, :has_comment) }
  shared_let(:role) do
    create(:project_role, permissions: %i[view_project view_project_attributes export_projects])
  end
  shared_let(:user) { create(:user) }

  let(:query) do
    build_stubbed(:project_query, select: %w[name] + comment_fields.map(&:comment_column_name))
  end

  before do
    login_as user
  end

  def create_projects(count)
    Array.new(count) do
      build(:project,
            custom_field_values: comment_fields.to_h { [it.id, "value"] },
            custom_comments: comment_fields.to_h { [it.id, "Comment on #{it.name}"] })
        .tap { it.save!(validate: false) }
        .tap { create(:member, project: it, principal: user, roles: [role]) }
    end
  end

  # Counts the queries of one export the way a request sees it: with a freshly loaded user, so that
  # permissions cached on the user by an earlier export do not hide queries.
  def export_query_count
    login_as User.find(user.id)
    RequestStore.clear!
    ActiveRecord::QueryRecorder.new { described_class.new(query).export! }.count
  end

  it "exports the comments of every project" do
    projects = create_projects(2)

    content = described_class.new(query).export!.content.delete_prefix("\xEF\xBB\xBF")

    expect(CSV.parse(content).drop(1))
      .to match_array(projects.map { [it.name] + comment_fields.map { |field| "Comment on #{field.name}" } })
  end

  it "does not run more queries when more projects are exported" do
    create_projects(2)
    export_query_count # warms caches that outlive a single export, e.g. the settings
    queries_for_two_projects = export_query_count

    create_projects(4)

    expect(export_query_count).to eq queries_for_two_projects
  end
end
