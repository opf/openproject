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

RSpec.describe Journal::WorkPackageJournals::Scopes::AllowedTo do
  subject(:allowed) { Journal::WorkPackageJournal.allowed_to(user, :view_work_packages).pluck(:project_id) }

  shared_let(:visible_project) { create(:project) }
  shared_let(:hidden_project) { create(:project) }
  shared_let(:role) { create(:project_role, permissions: %i[view_work_packages]) }

  shared_let(:work_package) do
    create(:work_package,
           project: hidden_project,
           journals: {
             2.days.ago => { project_id: visible_project.id },
             1.day.ago => { project_id: hidden_project.id }
           })
  end

  context "for a member of the project of only some of the journals" do
    let(:user) { create(:user, member_with_roles: { visible_project => role }) }

    it "returns the journals from while the work package was in that project" do
      expect(allowed).to eq [visible_project.id]
    end
  end

  context "for a user the work package is shared with" do
    let(:user) { create(:user) }
    let(:share_role) { create(:view_work_package_role) }

    before do
      create(:work_package_member, entity: work_package, user:, roles: [share_role])
    end

    it "returns every journal of the work package" do
      expect(allowed).to contain_exactly(visible_project.id, hidden_project.id)
    end

    context "when the share grants a different permission" do
      let(:share_role) { create(:work_package_role, permissions: %i[edit_work_packages]) }

      it { is_expected.to be_empty }
    end

    context "when the work package's current project is archived" do
      before { hidden_project.update_column(:active, false) }

      it { is_expected.to be_empty }
    end

    context "when the work package tracking module is disabled in its current project" do
      before { hidden_project.enabled_modules.where(name: "work_package_tracking").destroy_all }

      it { is_expected.to be_empty }
    end
  end

  context "for a user the work package is shared with through a group" do
    let(:user) { create(:user) }

    before do
      group = create(:group, members: [user])
      # The service is what propagates the share to the group's users.
      Members::CreateService
        .new(user: create(:admin), contract_class: EmptyContract)
        .call(principal: group,
              project_id: hidden_project.id,
              entity: work_package,
              role_ids: [create(:view_work_package_role).id])
    end

    it "returns every journal of the work package" do
      expect(allowed).to contain_exactly(visible_project.id, hidden_project.id)
    end
  end

  context "for the anonymous user" do
    let(:user) { User.anonymous }

    before { create(:anonymous_role, permissions: %i[view_work_packages]) }

    it { is_expected.to be_empty }

    context "when the project of some of the journals is public" do
      before { visible_project.update_column(:public, true) }

      it "returns the journals from while the work package was in that project" do
        expect(allowed).to eq [visible_project.id]
      end
    end
  end

  context "for an admin" do
    let(:user) { create(:admin) }

    before { hidden_project.update_column(:active, false) }

    it "decides by the journal's project rather than the work package's current one" do
      expect(allowed).to eq [visible_project.id]
    end
  end

  context "for a locked user" do
    let(:user) { create(:user, :locked, member_with_roles: { visible_project => role }) }

    it { is_expected.to be_empty }
  end
end
