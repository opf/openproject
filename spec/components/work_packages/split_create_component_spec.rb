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

RSpec.describe WorkPackages::SplitCreateComponent, type: :component do
  let(:project) { create(:project) }
  let(:component_options) { {} }

  subject do
    render_inline(described_class.new(project_identifier: project.identifier, **component_options))
  end

  it "renders as a section labeled as a new work package" do
    subject

    expect(page).to have_element(:section,
                                 class: "op-work-package-split-view",
                                 "aria-label": I18n.t("work_packages.split_view.new_work_package"))
  end

  context "with a custom aria label" do
    let(:component_options) { { aria_label: "New task" } }

    it "uses the given label" do
      subject

      expect(page).to have_element(:section, class: "op-work-package-split-view", "aria-label": "New task")
    end
  end
end
