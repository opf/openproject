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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe Queries::Principals::Filters::IdFilter do
  describe "#value_objects" do
    shared_let(:role) { create(:project_role, permissions: %i[view_project]) }
    shared_let(:visible_project) { create(:project) }
    shared_let(:hidden_project) { create(:project) }

    shared_let(:current_user) { create(:user, member_with_roles: { visible_project => role }) }
    shared_let(:visible_user) { create(:user, member_with_roles: { visible_project => role }) }
    shared_let(:hidden_user) { create(:user, member_with_roles: { hidden_project => role }) }

    let(:instance) do
      described_class.create!.tap do |filter|
        filter.values = [visible_user.id.to_s, hidden_user.id.to_s]
        filter.operator = "="
      end
    end

    before do
      login_as current_user
    end

    it "omits principals the current user cannot see" do
      expect(instance.value_objects).to contain_exactly(visible_user)
    end
  end
end
