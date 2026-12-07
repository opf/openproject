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

RSpec.describe Queries::Principals::Filters::MemberFilter do
  describe "#apply_to" do
    subject { instance.apply_to(Principal) }

    shared_let(:role) { create(:project_role, permissions: %i[view_project]) }
    shared_let(:visible_project) { create(:project) }
    shared_let(:hidden_project) { create(:project) }

    shared_let(:current_user) { create(:user, member_with_roles: { visible_project => role }) }
    shared_let(:user_in_both_projects) do
      create(:user, member_with_roles: { visible_project => role, hidden_project => role })
    end

    let(:instance) do
      described_class.create!.tap do |filter|
        filter.values = values
        filter.operator = operator
      end
    end

    before do
      login_as current_user
    end

    context "with the = operator" do
      let(:operator) { "=" }

      context "for a visible project" do
        let(:values) { [visible_project.id.to_s] }

        it "returns the members of the project" do
          expect(subject).to contain_exactly(current_user, user_in_both_projects)
        end
      end

      context "for a visible project given by its identifier" do
        let(:values) { [visible_project.identifier] }

        it "returns the members of the project" do
          expect(subject).to contain_exactly(current_user, user_in_both_projects)
        end
      end

      context "for a project hidden from the current user given by its identifier" do
        let(:values) { [hidden_project.identifier] }

        it "returns no principals" do
          expect(subject).to be_empty
        end
      end

      context "for a project hidden from the current user" do
        let(:values) { [hidden_project.id.to_s] }

        it "returns no principals" do
          expect(subject).to be_empty
        end
      end
    end

    context "with the ! operator" do
      let(:operator) { "!" }

      context "for a visible project" do
        let(:values) { [visible_project.id.to_s] }

        it "excludes the members of the project" do
          expect(subject).not_to include(current_user, user_in_both_projects)
        end
      end

      context "for a project hidden from the current user" do
        let(:values) { [hidden_project.id.to_s] }

        it "does not exclude the members of the project" do
          expect(subject).to include(current_user, user_in_both_projects)
        end
      end
    end
  end
end
