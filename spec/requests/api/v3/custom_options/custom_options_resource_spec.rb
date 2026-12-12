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

RSpec.describe "API v3 Custom Options resource", :aggregate_failures do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  shared_let(:type) { create(:type) }
  shared_let(:project) { create(:project, types: [type]) }
  let(:user) do
    create(:user, member_with_roles: { project => role })
  end
  let(:role) { create(:project_role, permissions:) }

  let(:modification) { nil }

  subject(:response) { last_response }

  describe "GET api/v3/custom_options/:id" do
    let(:path) { api_v3_paths.custom_option item.legacy_option_id }

    before do
      modification&.call
      allow(User)
        .to receive(:current)
              .and_return(user)
      get path
    end

    describe "WorkPackageCustomField" do
      shared_let(:custom_field) { create(:list_wp_custom_field, types: [type]) }
      shared_let(:item) do
        create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Legacy", legacy_option_id: 4711)
      end

      context "when being allowed" do
        let(:permissions) { [:view_work_packages] }

        it "renders the item that replaced the custom option" do
          expect(subject.status)
            .to be(200)

          expect(response.body)
            .to be_json_eql("HierarchyItem".to_json)
                  .at_path("_type")

          expect(response.body)
            .to be_json_eql(item.id.to_json)
                  .at_path("id")

          expect(response.body)
            .to be_json_eql(item.label.to_json)
                  .at_path("label")

          expect(response.body)
            .to be_json_eql(api_v3_paths.custom_field_item(item.id).to_json)
                  .at_path("_links/self/href")
        end
      end

      context "when the item is a project-specific value not usable in the user's projects",
              with_ee: %i[project_specific_list_values] do
        let(:permissions) { [:view_work_packages] }
        let(:modification) do
          -> do
            custom_field.update!(project_specific_value_restriction: "allow")
            create(:project_specific_value_restriction, project: create(:project), hierarchy_item: item)
          end
        end

        it "is 404" do
          expect(subject.status)
            .to be(404)
        end
      end

      context "when the user cannot see any project the field applies to" do
        let(:user) { create(:user) }

        it "is 404" do
          expect(subject.status)
            .to be(404)
        end
      end

      context "when the field is on no type" do
        let(:permissions) { [:view_work_packages] }
        let(:modification) { -> { custom_field.form_configurations.each { it.custom_field_ids -= [custom_field.id] } } }

        it "is 404" do
          expect(subject.status)
            .to be(404)
        end
      end
    end

    describe "ProjectCustomField" do
      shared_let(:custom_field) { create(:list_project_custom_field, projects: [project]) }
      shared_let(:item) do
        create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Legacy", legacy_option_id: 4711)
      end

      context "when being allowed" do
        let(:permissions) { %i[view_project view_project_attributes] }

        it "renders the item that replaced the custom option" do
          expect(subject.status)
            .to be(200)

          expect(response.body)
            .to be_json_eql(item.id.to_json)
                  .at_path("id")
        end
      end

      context "when custom field is not activated in a visible project" do
        shared_let(:other_project) { create(:project) }
        shared_let(:other_custom_field) { create(:list_project_custom_field, projects: [other_project]) }
        shared_let(:other_item) do
          create(:hierarchy_item, parent: other_custom_field.hierarchy_root, label: "Other", legacy_option_id: 4712)
        end

        let(:permissions) { [:view_project] }
        let(:path) { api_v3_paths.custom_option other_item.legacy_option_id }

        it "is 404" do
          expect(subject.status)
            .to be(404)
        end
      end

      context "when lacking permission" do
        let(:user) { User.anonymous }
        let(:permissions) { [] }

        it_behaves_like "forbidden response based on login_required"
      end
    end

    describe "TimeEntryCustomField" do
      shared_let(:custom_field) { create(:time_entry_custom_field, :list) }
      shared_let(:item) do
        create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Legacy", legacy_option_id: 4711)
      end

      context "when being allowed with log_time" do
        let(:permissions) { [:log_time] }

        it "is successful" do
          expect(subject.status)
            .to be(200)
        end
      end

      context "when being allowed with log_own_time" do
        let(:permissions) { [:log_own_time] }

        it "is successful" do
          expect(subject.status)
            .to be(200)
        end
      end

      context "when lacking permission" do
        let(:user) { User.anonymous }
        let(:permissions) { [] }

        it_behaves_like "forbidden response based on login_required"
      end
    end

    describe "UserCustomField" do
      shared_let(:custom_field) { create(:user_custom_field, :list) }
      shared_let(:item) do
        create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Legacy", legacy_option_id: 4711)
      end
      let(:permissions) { [] }

      context "when the field is visible (not admin_only)" do
        it "is successful" do
          expect(subject.status).to be(200)
        end
      end

      context "when the field is admin_only" do
        let(:admin_only_field) { create(:user_custom_field, :list, :admin_only) }
        let(:item) do
          create(:hierarchy_item, parent: admin_only_field.hierarchy_root, label: "Legacy", legacy_option_id: 4712)
        end

        context "and user is not an admin" do
          it "is 404" do
            expect(subject.status).to be(404)
          end
        end

        context "and the user is an admin" do
          let(:user) { create(:admin) }

          it "is successful" do
            expect(subject.status).to be(200)
          end
        end
      end
    end

    describe "GroupCustomField" do
      shared_let(:custom_field) { create(:group_custom_field, :list) }
      shared_let(:item) do
        create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Legacy", legacy_option_id: 4711)
      end
      let(:permissions) { [] }

      context "when the field is visible (not admin_only)" do
        it "is successful" do
          expect(subject.status).to be(200)
        end
      end

      context "when the field is admin_only" do
        let(:admin_only_field) { create(:group_custom_field, :list, :admin_only) }
        let(:item) do
          create(:hierarchy_item, parent: admin_only_field.hierarchy_root, label: "Legacy", legacy_option_id: 4712)
        end

        context "and user is not an admin" do
          it "is 404" do
            expect(subject.status).to be(404)
          end
        end

        context "and user is an admin" do
          let(:user) { create(:admin) }

          it "is successful" do
            expect(subject.status).to be(200)
          end
        end
      end
    end

    context "when not existing" do
      let(:path) { api_v3_paths.custom_option 0 }
      let(:permissions) { [:view_work_packages] }

      it "is 404" do
        expect(subject.status)
          .to be(404)
      end
    end
  end
end
