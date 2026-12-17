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

RSpec.describe WorkPackages::CreateService, "default assignee from categories", type: :model do
  shared_let(:admin) { create(:admin) }
  shared_let(:type) { create(:type) }
  shared_let(:project) { create(:project, types: [type]) }
  shared_let(:default_status) { create(:default_status) }
  shared_let(:default_priority) { create(:default_priority) }

  let!(:alice) { create(:user, member_with_permissions: { project => %i[view_work_packages work_package_assigned] }) }
  let!(:bob) { create(:user, member_with_permissions: { project => %i[view_work_packages work_package_assigned] }) }
  let(:backend) { create(:category, project:, name: "Backend", assigned_to: alice) }
  let(:frontend) { create(:category, project:, name: "Frontend", assigned_to: bob) }
  let(:unassigned_category) { create(:category, project:, name: "Docs").tap { it.update!(assigned_to: nil) } }
  let(:explicit_assignee) { nil }
  let(:category_attributes) { { category_ids: categories.map(&:id) } }

  subject(:work_package) do
    described_class
      .new(user: admin)
      .call(project:, type:, subject: "WP", assigned_to: explicit_assignee, **category_attributes)
      .result
  end

  before { login_as(admin) }

  shared_examples "a category default assignee rule" do
    context "with a single category with a default assignee" do
      let(:categories) { [backend] }

      it { expect(work_package.assigned_to).to eq(alice) }

      context "when the work package already has an assignee" do
        let(:explicit_assignee) { bob }

        it { expect(work_package.assigned_to).to eq(bob) }
      end

      context "when the default assignee is no longer assignable" do
        before do
          backend
          alice.locked!
        end

        it { expect(work_package.assigned_to).to be_nil }
      end

      context "when the marker to skip the default assignee is set" do
        subject(:work_package) do
          described_class
            .new(user: admin)
            .call(project:, type:, subject: "WP", skip_default_assignee: true, **category_attributes)
            .result
        end

        it { expect(work_package.assigned_to).to be_nil }
      end
    end

    context "with a category without a default assignee" do
      let(:categories) { [unassigned_category] }

      it { expect(work_package.assigned_to).to be_nil }
    end
  end

  context "when multiple categories is off",
          with_flag: { work_package_multiple_categories: false },
          with_settings: { work_package_multiple_categories: false } do
    let(:category_attributes) { { category_id: categories.first.id } }

    it_behaves_like "a category default assignee rule"
  end

  context "when multiple categories is on",
          with_flag: { work_package_multiple_categories: true },
          with_settings: { work_package_multiple_categories: true } do
    it_behaves_like "a category default assignee rule"

    context "with several categories sharing one default assignee" do
      let(:categories) { [backend, create(:category, project:, name: "API", assigned_to: alice)] }

      it { expect(work_package.assigned_to).to eq(alice) }
    end

    context "with several categories with different default assignees" do
      let(:categories) { [backend, frontend] }

      it { expect(work_package.assigned_to).to be_nil }
    end

    context "with several categories where only one default assignee is assignable" do
      let(:categories) { [backend, frontend] }

      before do
        categories
        bob.locked!
      end

      it { expect(work_package.assigned_to).to eq(alice) }
    end

    context "with several categories where only one has a default assignee" do
      let(:categories) { [backend, unassigned_category] }

      it { expect(work_package.assigned_to).to eq(alice) }
    end
  end

  describe "changing categories on an existing work package",
           with_flag: { work_package_multiple_categories: true },
           with_settings: { work_package_multiple_categories: true } do
    let(:existing) { create(:work_package, project:, type:) }

    it "leaves the assignee untouched" do
      result = WorkPackages::UpdateService.new(user: admin, model: existing).call(category_ids: [backend.id])

      expect(result).to be_success
      expect(existing.reload.assigned_to).to be_nil
      expect(existing.categories).to contain_exactly(backend)
    end
  end
end
