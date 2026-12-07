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

RSpec.describe Meetings::ShowComponent, type: :component do
  shared_let(:project) { create(:project, enabled_module_names: %w[meetings]) }
  shared_let(:editor) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }

  let(:meeting) { create(:meeting, project:) }
  let!(:section) { create(:meeting_section, meeting:, title: "Planning") }
  let(:root) { rendered_component.find("div#meetings-show-component-agenda") }

  current_user { editor }

  subject(:rendered_component) do
    render_inline(described_class.new(meeting:))
    page
  end

  it "wires the agenda as the sortable-lists root with the meetings guard", :aggregate_failures do
    expect(root["data-controller"]).to eq("sortable-lists meetings--agenda")
    expect(root["data-action"].split).to contain_exactly(
      "sortable-lists:before-move->meetings--agenda#confirmMove",
      "turbo:before-morph-element->meetings--agenda#beforeMorph",
      "turbo:before-morph-attribute->meetings--agenda#keepMenuReady",
      "turbo:morph-element->meetings--agenda#afterMorph",
      "op-dispatched:meetings:agenda-reconciled@document->meetings--agenda#resetAfterReconcile"
    )
    expect(root["data-sortable-lists-sortable-lists--list-outlet"])
      .to eq("#meetings-show-component-agenda [data-controller~='sortable-lists--list']")
    expect(root["data-sortable-lists-sortable-lists--item-outlet"])
      .to eq("#meetings-show-component-agenda [data-controller~='sortable-lists--item']")
  end

  it "addresses each type's drop endpoint on the page's meeting" do
    templates = JSON.parse(root["data-sortable-lists-move-url-templates-value"])

    expect(templates).to eq(
      "meeting_section" => "/projects/#{project.identifier}/meetings/#{meeting.id}/sections/{id}/drop",
      "meeting_agenda_item" => "/projects/#{project.identifier}/meetings/#{meeting.id}/agenda_items/{id}/drop"
    )
  end

  it "holds the sections list and the backlog", :aggregate_failures do
    expect(root).to have_css("#meeting-section-new-item[data-controller~='sortable-lists--list']" \
                             "[data-sortable-lists--list-type-value='meeting_section']" \
                             "[data-sortable-lists--list-accepted-type-value='meeting_section']")
    expect(root).to have_css("[data-sortable-lists--list-id-value='#{meeting.backlog.id}']")
    expect(root).to have_sortable_item(section, type: "meeting_section", label: "Planning")
  end

  context "in a closed meeting" do
    let(:meeting) { create(:meeting, project:, state: :closed) }

    it "keeps the sortable-lists root for a reopen without any lists", :aggregate_failures do
      expect(root["data-controller"]).to eq("sortable-lists meetings--agenda")
      expect(rendered_component).to have_no_css("[data-controller~='sortable-lists--list']")
    end
  end
end
