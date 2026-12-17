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

RSpec.describe "Cost type projects", :skip_csrf, type: :rails_request do
  shared_let(:cost_type) { create(:cost_type, for_all_projects: false) }

  current_user { create(:admin) }

  let(:definition) { CostTypes::ProjectEnablement.new(subject: cost_type.reload, user: current_user) }
  let(:enable_in) { ->(project) { CostTypesProject.create!(cost_type:, project:) } }
  let(:unauthorized_user) { create(:user, global_permissions: %i[add_project manage_user]) }

  it_behaves_like "a project enablement endpoint"

  describe "enable_all" do
    let(:turbo_stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

    it "enables the cost type for all projects", :aggregate_failures do
      post definition.path(:enable_all, value: "1"), headers: turbo_stream_headers

      expect(response).to have_http_status(:ok)
      expect(cost_type.reload).to be_for_all_projects
    end

    it "limits the cost type to its projects again" do
      cost_type.update!(for_all_projects: true)

      post definition.path(:enable_all, value: "0"), headers: turbo_stream_headers

      expect(cost_type.reload).not_to be_for_all_projects
    end
  end
end
