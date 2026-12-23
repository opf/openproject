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

RSpec.describe "API v3 group resource with malformed member links",
               content_type: :json do
  include API::V3::Utilities::PathHelper

  shared_let(:project) { create(:project) }
  shared_let(:role) { create(:project_role) }
  shared_let(:member) { create(:user, member_with_roles: { project => role }) }

  let(:group) { create(:group, member_with_roles: { project => role }, members: [member]) }

  current_user { create(:admin) }

  subject(:response) { last_response }

  describe "PATCH api/v3/groups/:id" do
    let(:path) { api_v3_paths.group group.id }
    let(:body) { { _links: { members: [{ bogus: 1 }] } }.to_json }

    before do
      group
      perform_enqueued_jobs do
        patch path, body
      end
    end

    it "rejects the request naming the link that was rejected" do
      expect(response.status).to be_between(400, 422)
      expect(response.body).to include("members")
    end

    it "does not remove the existing members" do
      expect(group.reload.users).to contain_exactly(member)
    end
  end
end
