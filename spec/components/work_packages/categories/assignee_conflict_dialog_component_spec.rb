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

require "rails_helper"

RSpec.describe WorkPackages::Categories::AssigneeConflictDialogComponent, type: :component do
  shared_let(:project) { create(:project) }
  shared_let(:assignable) { %i[view_work_packages work_package_assigned] }
  shared_let(:alice) { create(:user, firstname: "Alice", member_with_permissions: { project => assignable }) }
  shared_let(:bob) { create(:user, firstname: "Bob", member_with_permissions: { project => assignable }) }
  shared_let(:alpha) { create(:category, project:, name: "Alpha", assigned_to: alice) }
  shared_let(:beta) { create(:category, project:, name: "Beta", assigned_to: bob) }

  let(:assignee) { nil }
  let(:category_ids) { [alpha.id, beta.id] }
  let(:conflict) { WorkPackages::Categories::AssigneeConflict.new(project:, category_ids:, assignee:) }

  before do
    login_as(alice)
    render_inline(described_class.new(conflict:))
  end

  subject(:rendered) { page }

  context "without an assignee" do
    it "lists the candidates and preselects assigning" do
      expect(rendered).to have_text("This work package has no assignee yet.")
      expect(rendered).to have_text("These categories have different default assignees. Who should be assigned?")
      expect(rendered).to have_checked_field("Assign to")
      expect(rendered).to have_unchecked_field("Keep assignee empty")
      expect(rendered).to have_select("Default assignee", options: ["#{alice.name} (Alpha)", "#{bob.name} (Beta)"])
      expect(rendered).to have_text("The default assignees of the selected categories are ignored")
      expect(rendered).to have_text("Select which of the default assignees to use")
    end

    it "renders Apply disabled until the dialog controller connects" do
      expect(rendered).to have_button("Apply", disabled: true)
    end
  end

  context "with an assignee" do
    let(:assignee) { bob }

    it "preselects keeping the assignee" do
      expect(rendered).to have_text("This work package is assigned to")
      expect(rendered).to have_checked_field("Keep #{bob.name}")
      expect(rendered).to have_unchecked_field("Assign to")
    end

    context "when the assignee is also a default assignee" do
      let(:assignee) { alice }

      it "offers the assignee only as the kept choice" do
        expect(rendered).to have_checked_field("Keep #{alice.name}")
        expect(rendered).to have_select("Default assignee", options: ["#{bob.name} (Beta)"])
      end
    end

    context "when a candidate stands for several categories" do
      let(:assignee) { nil }
      let(:gamma) { create(:category, project:, name: "Gamma", assigned_to: bob) }
      let(:category_ids) { [alpha.id, beta.id, gamma.id] }

      it "joins the category names as a sentence" do
        expect(rendered).to have_select("Default assignee", options: ["#{alice.name} (Alpha)", "#{bob.name} (Beta and Gamma)"])
      end
    end
  end

  context "when several categories share the only other default assignee" do
    let(:carol) { create(:user, firstname: "Carol", member_with_permissions: { project => assignable }) }
    let(:assignee) { carol }
    let(:category_ids) { [alpha.id, gamma.id] }
    let(:gamma) { create(:category, project:, name: "Gamma", assigned_to: alice) }

    it "words the question for what can be chosen" do
      expect(rendered).to have_text("These categories have different default assignees. Who should be assigned?")
      expect(rendered).to have_select("Default assignee", options: ["#{alice.name} (Alpha and Gamma)"])
    end
  end

  context "when the assignee is the default of all but one category" do
    let(:assignee) { alice }

    it "names the category that offers a different assignee" do
      expect(rendered).to have_text("The category Beta has a different default assignee. Who should be assigned?")
    end
  end

  context "with a single category" do
    let(:category_ids) { [alpha.id] }
    let(:assignee) { bob }

    it "names the category in the question" do
      expect(rendered).to have_text("The category Alpha has a different default assignee. Who should be assigned?")
      expect(rendered).to have_text("The default assignee of the selected category is ignored")
      expect(rendered).to have_text("Assigns the default assignee of the category")
    end
  end
end
