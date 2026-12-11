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
require "services/base_services/behaves_like_create_service"

RSpec.describe WorkPackageTypes::CreateService, type: :model do
  it_behaves_like "BaseServices create service" do
    let(:factory) { :type }
    let(:model_class) { Type }
  end

  describe "the base workflow" do
    let(:status) { create(:status, name: "Backlog") }

    it "defaults to the given status" do
      service_call = described_class.new(user: create(:admin)).call(name: "Epic", default_status_id: status.id)

      expect(service_call).to be_success
      expect(service_call.result.default_variant.workflow.default_status).to eq(status)
    end
  end
end
