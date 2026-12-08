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

RSpec.describe "API v3 Principals resource" do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  describe "#GET /api/v3/principals" do
    shared_let(:project) { create(:project) }
    shared_let(:other_project) { create(:project) }
    shared_let(:non_member_project) { create(:project) }
    shared_let(:other_user) do
      create(:user,
             member_with_permissions: { other_project => %i[view_project] },
             lastname: "Bbbb")
    end
    shared_let(:user_in_non_member_project) do
      create(:user,
             member_with_permissions: { non_member_project => %i[view_project] },
             lastname: "Cccc")
    end
    shared_let(:group) do
      create(:group,
             member_with_permissions: { project => %i[view_project] },
             lastname: "Gggg")
    end
    shared_let(:placeholder_user) do
      create(:placeholder_user,
             member_with_permissions: { project => %i[view_project] },
             name: "Pppp")
    end

    subject(:response) { last_response }

    let(:path) do
      api_v3_paths.path_for :principals, filters: filter, sort_by: order, select:
    end
    let(:order) { { name: :desc } }
    let(:filter) { nil }
    let(:select) { nil }
    let(:role) { create(:project_role, permissions:) }
    let(:standard_global_role) { nil }
    let(:permissions) { [] }
    let(:user) do
      user = create(:user,
                    member_with_roles: { project => role },
                    lastname: "Aaaa",
                    mail: "aaaa@example.com")

      create(:member,
             project: other_project,
             principal: user,
             roles: [role])

      user
    end

    current_user { user }

    before do
      standard_global_role
      get path
    end

    it "succeeds" do
      expect(response)
        .to have_http_status(200)
    end

    it_behaves_like "API V3 collection response", 4, 4 do
      let(:elements) { [placeholder_user, group, other_user, user] }
    end

    context "with a filter for project the user is member in" do
      let(:filter) do
        [{ member: { operator: "=", values: [project.id.to_s] } }]
      end

      it_behaves_like "API V3 collection response", 3, 3
    end

    context "with a filter for a project the user is not member in" do
      shared_let(:other_user_in_non_member_project) do
        create(:member,
               project: non_member_project,
               principal: other_user,
               roles: [create(:project_role, permissions: %i[view_project])])
      end

      context "with the = operator" do
        let(:filter) do
          [{ member: { operator: "=", values: [non_member_project.id.to_s] } }]
        end

        it_behaves_like "API V3 collection response", 0, 0
      end

      context "with the ! operator" do
        let(:filter) do
          [{ member: { operator: "!", values: [non_member_project.id.to_s] } }]
        end

        it_behaves_like "API V3 collection response", 4, 4 do
          let(:elements) { [placeholder_user, group, other_user, user] }
        end
      end
    end

    context "with a filter for principals mentionable on a forum message" do
      let(:message) { create(:message, forum: create(:forum, project:)) }
      let(:filter) do
        [{ mentionable_on_message: { operator: "=", values: [message.id.to_s] } }]
      end

      it_behaves_like "API V3 collection response", 3, 3 do
        let(:elements) { [placeholder_user, group, user] }
      end
    end

    context 'with a filter for type "User"' do
      let(:filter) do
        [{ type: { operator: "=", values: ["User"] } }]
      end

      it_behaves_like "API V3 collection response", 2, 2, nil
    end

    context 'with a filter for type "Group"' do
      let(:filter) do
        [{ type: { operator: "=", values: ["Group"] } }]
      end

      it_behaves_like "API V3 collection response", 1, 1, "Group" do
        let(:elements) { [group] }
      end
    end

    context 'with a filter for type "PlaceholderUser"' do
      let(:filter) do
        [{ type: { operator: "=", values: ["PlaceholderUser"] } }]
      end

      it_behaves_like "API V3 collection response", 1, 1, "PlaceholderUser"
    end

    context "with a without a project membership" do
      let(:user) { create(:user) }

      # The user herself
      it_behaves_like "API V3 collection response", 1, 1, "User"
    end

    context "with a filter for any name attribute" do
      let(:filter) do
        [{ any_name_attribute: { operator: "~", values: ["aaaa@example.com"] } }]
      end

      context "when user has permission to view user emails" do
        let(:standard_global_role) { create :standard_global_role }

        it_behaves_like "API V3 collection response", 1, 1, "User"
      end

      context "when user does not have permission to view user emails" do
        it_behaves_like "API V3 collection response", 0, 0
      end
    end

    context "with a filter for typeahead" do
      let(:filter) do
        [{ typeahead: { operator: "**", values: ["aaaa@example.com"] } }]
      end

      context "when user has permission to view user emails" do
        let(:standard_global_role) { create :standard_global_role, permissions: %i[view_user_email] }

        it_behaves_like "API V3 collection response", 1, 1, "User"
      end

      context "when user does not have permission to view user emails" do
        it_behaves_like "API V3 collection response", 0, 0
      end
    end

    context "with a filter for id" do
      let(:filter) do
        [{ id: { operator: "=", values: [user.id.to_s] } }]
      end

      it_behaves_like "API V3 collection response", 1, 1, "User" do
        let(:elements) { [user] }
      end
    end

    context "with a filter for id with the `me` value" do
      let(:filter) do
        [{ id: { operator: "=", values: ["me"] } }]
      end

      it_behaves_like "API V3 collection response", 1, 1, "User" do
        let(:elements) { [current_user] }
      end
    end

    context "with the permission to `manage_members`" do
      let(:permissions) { [:manage_members] }

      # The user herself, the other user in the project, the group and the placeholder user
      it_behaves_like "API V3 collection response", 4, 4 do
        let(:elements) { [placeholder_user, group, other_user, user] }
      end
    end

    context "with the global permission to `view_all_principals`" do
      let(:standard_global_role) { create :standard_global_role, permissions: %i[view_all_principals] }

      # See's all user, even unrelated non_member_project
      it_behaves_like "API V3 collection response", 5, 5 do
        let(:elements) { [placeholder_user, group, user_in_non_member_project, other_user, user] }
      end
    end

    context "when signaling" do
      let(:select) { "total,count,elements/*" }

      let(:expected) do
        {
          total: 4,
          count: 4,
          _embedded: {
            elements: [
              {
                _type: "PlaceholderUser",
                id: placeholder_user.id,
                name: placeholder_user.name,
                email: "",
                _links: {
                  self: {
                    href: api_v3_paths.placeholder_user(placeholder_user.id),
                    title: placeholder_user.name
                  }
                }
              },
              {
                _type: "Group",
                id: group.id,
                name: group.name,
                email: "",
                _links: {
                  self: {
                    href: api_v3_paths.group(group.id),
                    title: group.name
                  }
                }
              },
              {
                _type: "User",
                id: other_user.id,
                name: other_user.name,
                _links: {
                  self: {
                    href: api_v3_paths.user(other_user.id),
                    title: other_user.name
                  }
                }
              },
              {
                _type: "User",
                id: user.id,
                name: user.name,
                firstname: user.firstname,
                lastname: user.lastname,
                email: user.mail,
                _links: {
                  self: {
                    href: api_v3_paths.user(user.id),
                    title: user.name
                  }
                }
              }
            ]
          }
        }
      end

      it "is the reduced set of properties of the embedded elements" do
        expect(last_response.body)
          .to be_json_eql(expected.to_json)
      end
    end

    # This request is executed like this by the user dropdown in the frontend
    # INFO -- : duration=55.89 db=29.21 view=26.68 status=200 method=GET path=/api/v3/principals params={"filters"=>"[{\"status\":{\"operator\":\"!\",\"values\":[\"3\"]}},{\"type\":{\"operator\":\"=\",\"values\":[\"User\",\"Group\",\"PlaceholderUser\"]}},{\"member\":{\"operator\":\"*\",\"values\":[]}}]", "pageSize"=>"-1", "select"=>"elements/id,elements/name,elements/self,total,count,pageSize"} host=localhost user=4
    describe "REGRESSION #50930: When the user is member of multiple projects, filtering for memberships and using select" do
      let(:filter) do
        [
          { status: { operator: "!", values: ["3"] } },
          { type: { operator: "=", values: ["User", "Group", "PlaceholderUser"] } },
          { member: { operator: "*", values: [] } }
        ]
      end

      let(:select) { "elements/id,elements/name,elements/self,total,count,pageSize" }

      let(:expected) do
        {
          count: 4,
          total: 4,
          pageSize: 20,
          _embedded: {
            elements: [
              {
                id: placeholder_user.id,
                name: placeholder_user.name,
                _links: {
                  self: {
                    href: api_v3_paths.placeholder_user(placeholder_user.id),
                    title: placeholder_user.name
                  }
                }
              },
              {
                id: group.id,
                name: group.name,
                _links: {
                  self: {
                    href: api_v3_paths.group(group.id),
                    title: group.name
                  }
                }
              },
              {
                id: other_user.id,
                name: other_user.name,
                _links: {
                  self: {
                    href: api_v3_paths.user(other_user.id),
                    title: other_user.name
                  }
                }
              },
              # The user is member of multiple projects, we still expect them to only be included once in our result set
              {
                id: user.id,
                name: user.name,
                _links: {
                  self: {
                    href: api_v3_paths.user(user.id),
                    title: user.name
                  }
                }
              }
            ]
          }
        }
      end

      it "contains each user element only once" do
        pending "This is just a fix to note that we have the bug, the fix will be done in the frontend at first, then we can come back here"
        expect(last_response.body).to be_json_eql(expected.to_json)
      end
    end
  end

  describe "#GET /api/v3/principals/:id" do
    let(:principal) { create(:user) }

    current_user { create(:admin) }

    before { get "/api/v3/principals/#{principal.id}" }

    it "returns the visible principal" do
      expect(last_response).to have_http_status(200)
      expect(last_response.body).to be_json_eql(principal.id.to_json).at_path("id")
    end
  end
end
