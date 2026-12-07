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

RSpec.describe API::V3::AI::TextActionsByWorkPackageAPI,
               with_flag: { ai_text_actions: true } do
  include API::V3::Utilities::PathHelper

  shared_let(:type) { create(:type) }
  shared_let(:other_type) { create(:type) }
  shared_let(:project) { create(:project, types: [type, other_type]) }
  shared_let(:work_package) { create(:work_package, project:, type:) }

  shared_let(:everywhere_action) { create(:ai_text_action, position: 3, label: "Everywhere") }
  shared_let(:all_types_action) do
    create(:ai_text_action, :in_descriptions, position: 1, label: "All types")
  end
  shared_let(:matching_type_action) do
    create(:ai_text_action, :for_specific_types, position: 2, label: "Matching type", types: [type])
  end
  shared_let(:other_type_action) do
    create(:ai_text_action, :for_specific_types, types: [other_type])
  end
  shared_let(:inactive_action) { create(:ai_text_action, active: false) }

  let(:permissions) { %i[view_work_packages edit_work_packages] }
  let(:gateway) { AI::TextTransforms::FakeGateway.new }
  let(:path) { api_v3_paths.ai_text_actions_by_work_package(work_package.id) }

  current_user { create(:user, member_with_permissions: { project => permissions }) }

  before do
    allow(AI::TextTransforms::Gateway).to receive(:build).and_return(gateway)

    get path
  end

  describe "GET /api/v3/work_packages/:id/ai_text_actions" do
    context "with edit permission" do
      it_behaves_like "API V3 collection response", 3, 3, "AITextAction" do
        let(:elements) { [all_types_action, matching_type_action, everywhere_action] }
      end

      it "links to itself" do
        expect(last_response.body).to be_json_eql(path.to_json).at_path("_links/self/href")
      end
    end

    context "when the feature flag is off", with_flag: { ai_text_actions: false } do
      it_behaves_like "API V3 collection response", 0, 0, "AITextAction"
    end

    context "when the gateway is not ready" do
      let(:gateway) { AI::TextTransforms::FakeGateway.new(ready: false) }

      it_behaves_like "API V3 collection response", 0, 0, "AITextAction"
    end

    context "without edit permission" do
      let(:permissions) { %i[view_work_packages] }

      it_behaves_like "unauthorized access"
    end

    context "for an invisible work package" do
      let(:path) { api_v3_paths.ai_text_actions_by_work_package(create(:work_package).id) }

      it_behaves_like "not found", I18n.t("api_v3.errors.not_found.work_package")
    end
  end

  describe "GET /api/v3/work_packages/:id/ai_text_actions?area=comments" do
    shared_let(:comments_action) { create(:ai_text_action, :in_comments, position: 4, label: "Comments only") }

    let(:path) { api_v3_paths.ai_text_actions_by_work_package(work_package.id, area: "comments") }
    let(:permissions) { %i[view_work_packages add_work_package_comments] }

    it "lists the actions for comments and the actions usable everywhere, but no actions of work package types" do
      labels = JSON.parse(last_response.body).dig("_embedded", "elements").pluck("label")

      expect(labels).to contain_exactly("Everywhere", "Comments only")
    end

    it "links to itself with the area" do
      expect(last_response.body).to be_json_eql(path.to_json).at_path("_links/self/href")
    end

    context "without the permission to comment" do
      let(:permissions) { %i[view_work_packages] }

      it_behaves_like "unauthorized access"
    end

    context "for an unknown area" do
      let(:path) { "#{api_v3_paths.ai_text_actions_by_work_package(work_package.id)}?area=wiki" }

      it "is rejected" do
        expect(last_response).to have_http_status(:bad_request)
      end
    end
  end
end
