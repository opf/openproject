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

RSpec.describe Queries::Principals::Filters::AccessToAnythingInProjectFilter do
  describe "#apply_to" do
    shared_let(:role) { create(:project_role) }
    shared_let(:project) { create(:project) }
    shared_let(:other_project) { create(:project) }
    shared_let(:user) { create(:user, member_with_roles: { project => role, other_project => role }) }
    shared_let(:user_in_project) { create(:user, member_with_roles: { project => role }) }
    shared_let(:user_in_other_project) { create(:user, member_with_roles: { other_project => role }) }

    let(:instance) { described_class.create!(name: :access_to_anything_in_project, operator: "=", values:) }

    subject { instance.apply_to(Principal) }

    current_user { user }

    it_behaves_like "filter by project identifiers" do
      let(:project_records) { [user, user_in_project] }
      let(:other_project_records) { [user, user_in_other_project] }
    end

    context "with the identifier of a project the user cannot see" do
      let(:values) { [create(:project).identifier] }

      it "is invalid" do
        expect(instance).not_to be_valid
      end
    end
  end
end
