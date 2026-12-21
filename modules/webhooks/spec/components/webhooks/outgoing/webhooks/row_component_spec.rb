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

RSpec.describe Webhooks::Outgoing::Webhooks::RowComponent, type: :component do
  subject(:rendered_component) do
    render_inline(Webhooks::Outgoing::Webhooks::TableComponent.new(rows: [webhook]))
  end

  describe "Name" do
    let(:webhook) { build_stubbed(:webhook, name: "Hook me up") }

    it "renders name as link to the webhook" do
      expect(rendered_component).to have_link "Hook me up", href: "/admin/settings/webhooks/#{webhook.id}"
    end
  end

  describe "Enabled" do
    context "when enabled" do
      let(:webhook) { build_stubbed(:webhook, enabled: true) }

      it "renders a labelled checkmark" do
        expect(rendered_component).to have_octicon :check
        expect(rendered_component).to have_css("svg.octicon-check[aria-label='Webhook is enabled']")
      end
    end

    context "when disabled" do
      let(:webhook) { build_stubbed(:webhook, enabled: false) }

      it "renders no checkmark, but a screen reader text" do
        expect(rendered_component).not_to have_octicon :check
        expect(rendered_component).to have_css(".sr-only", text: "Webhook is disabled", visible: :all)
      end
    end
  end

  describe "Actions" do
    let(:webhook) { build_stubbed(:webhook) }

    it "renders an action menu" do
      expect(rendered_component).to have_test_selector "webhook-row-menu"
    end
  end

  describe "Enabled Projects" do
    context "when all projects enabled" do
      let(:webhook) { build_stubbed(:webhook, all_projects: true) }

      it "renders 'All projects'" do
        expect(rendered_component).to have_text "All projects"
      end
    end

    context "when some projects are enabled" do
      let(:webhook) { create(:webhook, all_projects: false, projects: create_list(:project, 2)) }

      it "renders 'X projects'" do
        expect(rendered_component).to have_text "2 projects"
      end
    end

    context "when no projects are enabled" do
      let(:webhook) { build_stubbed(:webhook, all_projects: false) }

      it "renders 'No projects'" do
        expect(rendered_component).to have_octicon :alert
        expect(rendered_component).to have_text "No projects"
      end
    end
  end

  describe "Events" do
    let(:webhook) { create(:webhook, event_names:) }

    context "when no events are enabled" do
      let(:event_names) { [] }

      it "renders 'No events'" do
        expect(rendered_component).to have_octicon :alert
        expect(rendered_component).to have_text "No events"
      end
    end

    context "when some events are enabled" do
      let(:event_names) { ["project:created", "work_package_comment:comment"] }

      it "renders events list grouped by Resource", :aggregate_failures do
        expect(rendered_component).to have_list do |list|
          expect(list).to have_list_item count: 2
          expect(list).to have_list_item "Projects (Created)"
          expect(list).to have_list_item "Work package comments (Comment)"
        end
      end
    end
  end
end
