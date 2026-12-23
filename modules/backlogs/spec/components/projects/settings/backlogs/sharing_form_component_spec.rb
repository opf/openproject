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

RSpec.describe Projects::Settings::Backlogs::SharingFormComponent, type: :component do
  shared_let(:user) { create(:admin) }
  current_user { user }

  let(:sprint_sharing) { "share_subprojects" }
  let(:project) { create(:project, sprint_sharing:) }
  let(:only_fallback_allowed) { false }

  let(:subprojects_info) { I18n.t("projects.settings.backlog_sharing.options.share_subprojects.info") }

  subject(:rendered_component) { render_inline(described_class.new(project:, only_fallback_allowed:)) }

  context "with the team_managed_sprints feature flag active", with_flag: { team_managed_sprints: true } do
    it "renders the sprint sharing configuration with centrally managed sprints checked" do
      expect(rendered_component).to have_text("Sprint sharing configuration")
      expect(rendered_component).to have_text("Define the level of control workspaces have over their shared sprints.")
      expect(rendered_component).to have_checked_field("Centrally managed sprints")
      expect(rendered_component).to have_unchecked_field("Team managed sprints")
    end

    context "when team managed sprints are stored" do
      let(:project) { create(:project, sprint_sharing:, sprint_management: "team_managed") }

      it "renders team managed sprints checked" do
        expect(rendered_component).to have_checked_field("Team managed sprints")
        expect(rendered_component).to have_unchecked_field("Centrally managed sprints")
      end
    end

    it "does not render the subprojects info banner" do
      expect(rendered_component).to have_no_text(:all, subprojects_info)
    end

    context "when sharing with all projects" do
      let(:sprint_sharing) { "share_all_projects" }

      it "shows the sprint sharing configuration" do
        expect(rendered_component).to have_field("Team managed sprints")
      end
    end

    %w[no_sharing receive_shared].each do |mode|
      context "when the sprint sharing mode is #{mode}" do
        let(:sprint_sharing) { mode }

        it "renders the sprint sharing configuration hidden" do
          expect(rendered_component).to have_no_field("Team managed sprints")
          expect(rendered_component).to have_field("Team managed sprints", visible: :hidden)
        end
      end
    end

    context "when only the fallback is allowed" do
      let(:only_fallback_allowed) { true }

      it "disables the sprint sharing configuration" do
        expect(rendered_component).to have_field("Centrally managed sprints", disabled: true)
        expect(rendered_component).to have_field("Team managed sprints", disabled: true)
      end
    end
  end

  context "with the team_managed_sprints feature flag inactive", with_flag: { team_managed_sprints: false } do
    it "does not render the sprint sharing configuration" do
      expect(rendered_component).to have_no_text(:all, "Sprint sharing configuration")
      expect(rendered_component).to have_no_field("Team managed sprints", visible: :all)
    end

    it "renders the subprojects info banner" do
      expect(rendered_component).to have_text(subprojects_info)
    end
  end
end
