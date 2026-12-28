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

RSpec.describe Admin::CustomFields::Hierarchy::ItemComponent, type: :component,
                                                              with_ee: %i[custom_field_hierarchies] do
  let(:custom_field) { create(:wp_custom_field, :hierarchy) }
  let(:germany) { create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Germany") }

  before { render_inline(described_class.new(item:, custom_field:)) }

  context "for a global item" do
    let(:item) { germany }

    it "does not mark the item as project-specific" do
      expect(page).not_to have_test_selector("op-hierarchy-item--project")
    end
  end

  context "when showing the edit form" do
    let(:item) { germany }

    before { render_inline(described_class.new(item:, custom_field:, show_edit_form: true)) }

    it "offers no visible handle, so that the form itself cannot be dragged", :aggregate_failures do
      expect(page).to have_test_selector("op-custom-fields--new-item-form")
      expect(page).to have_css("[hidden][data-sortable-lists--item-target='handle']", visible: :all, count: 1)
      expect(page).to have_no_css(".DragHandle", visible: :all)
    end
  end

  context "for a project item" do
    let(:item) { create(:hierarchy_item, parent: germany, label: "Cologne", project: create(:project, name: "Scrum project")) }

    it "names the project the item is specific to" do
      expect(page).to have_test_selector("op-hierarchy-item--project", text: "Project-specific: Scrum project")
    end
  end
end
