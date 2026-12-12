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
require "rack/test"

RSpec.describe "API v3 Sprint resource on project", content_type: :json do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  shared_let(:project) { create(:project, public: false) }
  shared_let(:other_project) { create(:project, public: false) }
  shared_let(:project_without_permission) { create(:project, public: false) }
  shared_let(:sprint) { create(:sprint, project:) }
  shared_let(:finished_sprint) { create(:sprint, :completed, project:) }
  shared_let(:other_sprint) { create(:sprint, project: other_project) }
  shared_let(:sprint_without_permission) { create(:sprint, project: project_without_permission) }

  let(:permissions) { %i[view_sprints] }

  current_user do
    create(:user,
           member_with_permissions: {
             project => permissions,
             other_project => permissions
           })
  end

  describe "GET /api/v3/projects/:id/sprints" do
    let(:get_path) { api_v3_paths.project_sprints(project.id) }

    before do
      get get_path
    end

    context "for a user with view_sprints permission" do
      it_behaves_like "API V3 collection response", 2, 2, "Sprint" do
        let(:elements) { [finished_sprint, sprint] }
      end
    end

    context "for a user without view_sprints permission" do
      let(:permissions) { [] }

      it_behaves_like "unauthorized access"
    end

    context "for a user being not a project member at all" do
      let(:get_path) { api_v3_paths.project_sprints(project_without_permission.id) }

      it_behaves_like "not found"
    end

    context "with a leftover sprint in the project" do
      let(:leftover_sprint) { create(:sprint, project: other_project) }
      let(:returned_ids) { JSON.parse(last_response.body).dig("_embedded", "elements").pluck("id") }

      before do
        create(:work_package, project:, sprint: leftover_sprint)
        get get_path
      end

      it "lists the leftover sprint" do
        expect(returned_ids).to contain_exactly(sprint.id, finished_sprint.id, leftover_sprint.id)
      end

      context "when filtering for sprints assignable to the workspace" do
        let(:filters) { [{ assignableToWorkspace: { operator: "=", values: [project.id.to_s] } }] }
        let(:get_path) { "#{api_v3_paths.project_sprints(project.id)}?filters=#{CGI.escape(JSON.dump(filters))}" }

        it "lists neither leftover nor completed sprints" do
          expect(returned_ids).to contain_exactly(sprint.id)
        end
      end
    end
  end
end
