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

RSpec.describe "API v3 write payload with unknown or malformed properties",
               content_type: :json do
  include API::V3::Utilities::PathHelper

  create_shared_association_defaults_for_work_package_factory

  shared_let(:project) { create(:project, public: false) }
  shared_let(:role) do
    create(:project_role, permissions: %i[view_work_packages edit_work_packages assign_versions])
  end
  shared_let(:version) { create(:version, project:) }
  shared_let(:other_version) { create(:version, project:) }

  current_user { create(:user, member_with_roles: { project => role }) }

  let!(:work_package) { create(:work_package, project:) }
  let!(:work_package_version) do
    create(:work_package_version, work_package:, version:, kind: "target")
  end

  let(:base_params) { { lockVersion: work_package.lock_version } }

  subject(:response) { last_response }

  describe "PATCH /api/v3/work_packages/:id" do
    let(:patch_path) { api_v3_paths.work_package work_package.id }

    shared_examples_for "a rejected payload" do |attribute|
      it "responds with an error naming the attribute" do
        expect(response.status).to be_between(400, 422)
        expect(response.body).to include(attribute)
      end
    end

    shared_examples_for "target versions left alone" do
      it "does not change the target versions" do
        expect(work_package.reload.target_versions).to contain_exactly(version)
      end
    end

    context "with a malformed entry in a multi valued link" do
      let(:params) { base_params.merge(_links: { targetVersions: [{ bogus: 1 }] }) }

      before { patch patch_path, params.to_json }

      it_behaves_like "a rejected payload", "targetVersions"
      it_behaves_like "target versions left alone"
    end

    # Unknown keys are ignored rather than rejected, because the frontend echos back what was read,
    # including keys that are not declared for patching/writing
    context "with an unknown link" do
      let(:params) do
        base_params.merge(_links: { totallyBogus: { href: api_v3_paths.version(other_version.id) } })
      end

      before { patch patch_path, params.to_json }

      it "ignores it" do
        expect(response).to have_http_status(:ok)
      end

      it_behaves_like "target versions left alone"
    end

    context "with an unknown attribute" do
      let(:params) { base_params.merge(totallyBogus: "no such property") }

      before { patch patch_path, params.to_json }

      it "ignores it" do
        expect(response).to have_http_status(:ok)
      end
    end

    context "with an unknown link next to a known one" do
      let(:params) do
        base_params.merge(_links: { targetVersions: [{ href: api_v3_paths.version(other_version.id) }],
                                    totallyBogus: { href: api_v3_paths.version(other_version.id) } })
      end

      before { patch patch_path, params.to_json }

      it "applies the known link" do
        expect(response).to have_http_status(:ok)
        expect(work_package.reload.target_versions).to contain_exactly(other_version)
      end
    end

    context "with an unknown property next to a known one" do
      let(:params) { base_params.merge(subject: "A new subject", totallyBogus: "no such property") }

      before { patch patch_path, params.to_json }

      it "applies the known property" do
        expect(response).to have_http_status(:ok)
        expect(work_package.reload.subject).to eq("A new subject")
      end
    end

    context "with only a custom field attribute the user may not see" do
      let(:params) { base_params.merge(customField100000: "a value") }

      before { patch patch_path, params.to_json }

      it "responds with 200" do
        expect(response).to have_http_status(:ok)
      end
    end

    context "with only the lock version" do
      let(:params) { base_params }

      before { patch patch_path, params.to_json }

      it "responds with 200" do
        expect(response).to have_http_status(:ok)
      end
    end

    context "with an empty body" do
      let(:params) { {} }

      before { patch patch_path, params.to_json }

      it "is answered by the missing lock version, not as an unreadable body" do
        expect(response).to have_http_status(:conflict)
      end
    end

    # One object for a multi valued link is one value, so what is wrong here is only the href pointing at the
    # collection instead of a version, which the link parser rejects.
    context "with a single link pointing at the collection where a version is expected" do
      let(:params) do
        base_params.merge(_links: { targetVersions: { href: "#{patch_path}/targetVersions/-",
                                                      id: other_version.id.to_s } })
      end

      before { patch patch_path, params.to_json }

      it_behaves_like "a rejected payload", "targetVersions"

      it_behaves_like "target versions left alone"
    end

    context "with a collection link where a single link is expected" do
      let(:params) do
        base_params.merge(_links: { status: [{ href: api_v3_paths.status(work_package.status.id) }] })
      end

      before { patch patch_path, params.to_json }

      it "responds with an error instead of an internal error" do
        expect(response).to have_http_status(:bad_request)
        expect(response.body).to include("status")
      end
    end

    context "with an empty collection link" do
      let(:params) { base_params.merge(_links: { targetVersions: [] }) }

      before { patch patch_path, params.to_json }

      it "still clears the target versions" do
        expect(response).to have_http_status(:ok)
        expect(work_package.reload.target_versions).to be_empty
      end
    end
  end

  describe "POST /api/v3/work_packages/:id/form" do
    let(:form_path) { api_v3_paths.work_package_form work_package.id }
    let(:params) { base_params.merge(_links: { targetVersions: [{ bogus: 1 }] }) }

    before { post form_path, params.to_json }

    it "responds with an error naming the attribute" do
      expect(response).to have_http_status(:bad_request)
      expect(response.body).to include("targetVersions")
    end
  end
end
