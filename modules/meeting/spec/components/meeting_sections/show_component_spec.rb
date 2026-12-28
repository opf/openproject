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

RSpec.describe MeetingSections::ShowComponent, type: :component do
  shared_let(:project) { create(:project, enabled_module_names: %w[meetings]) }
  shared_let(:editor) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }
  shared_let(:viewer) { create(:user, member_with_permissions: { project => %i[view_meetings] }) }

  let(:meeting) { create(:meeting, project:) }
  let!(:meeting_section) { create(:meeting_section, meeting:, title: "Planning") }
  let!(:other_section) { create(:meeting_section, meeting:, title: "Review") }
  let!(:agenda_items) { create_list(:meeting_agenda_item, 2, meeting:, meeting_section:) }
  let(:user) { editor }

  current_user { user }

  subject(:rendered_component) do
    render_inline(described_class.new(meeting_section:))
    page
  end

  it "wires the section as a sortable section", :aggregate_failures do
    expect(rendered_component)
      .to have_sortable_item(meeting_section, type: "meeting_section", label: "Planning", count: 1)
    expect(rendered_component).to have_no_css("[data-sortable-lists--item-mobility-value]")
  end

  it "wires its Border Box as the agenda item list of the section", :aggregate_failures do
    expect(rendered_component).to have_css(".Box[data-controller~='sortable-lists--list']", count: 1) do |list|
      expect(list["data-sortable-lists--list-type-value"]).to eq("meeting_agenda_item")
      expect(list["data-sortable-lists--list-accepted-type-value"]).to eq("meeting_agenda_item")
      expect(list["data-sortable-lists--list-id-value"]).to eq(meeting_section.id.to_s)
      expect(list["data-sortable-lists--list-name-value"]).to eq("Planning")
    end
  end

  it "uses its Border Box as the drag preview" do
    expect(rendered_component).to have_css(".Box[data-sortable-lists--item-target='preview']", count: 1)
  end

  it_behaves_like "a Border Box sortable list", row_count: 3

  context "for the only, untitled section" do
    let!(:meeting_section) { create(:meeting_section, meeting:, title: "") }
    let!(:other_section) { nil }

    it "keeps the section in place while its items stay sortable", :aggregate_failures do
      expect(rendered_component)
        .to have_css("[data-sortable-lists--item-id-value='#{meeting_section.id}']" \
                     "[data-sortable-lists--item-mobility-value='fixed']")
      expect(rendered_component).to have_css(".Box[data-controller~='sortable-lists--list']")
    end
  end

  context "for the backlog" do
    subject(:rendered_component) do
      render_inline(described_class.new(meeting_section: meeting.backlog, current_occurrence: meeting))
      page
    end

    it "wires the backlog as an agenda item list, but not as a sortable section", :aggregate_failures do
      expect(rendered_component).to have_no_sortable_item(meeting.backlog)
      expect(rendered_component).to have_no_css("[data-sortable-lists--item-target='preview']")
      expect(rendered_component)
        .to have_css(".Box[data-controller~='sortable-lists--list'][data-sortable-lists--list-id-value='#{meeting.backlog.id}']")
    end

    it "renders its collapsible header with a stable id" do
      expect(rendered_component).to have_css("collapsible-header#meeting_section_#{meeting.backlog.id}-collapsible-header")
    end
  end

  context "for a viewer" do
    let(:user) { viewer }

    it "emits no sortable data", :aggregate_failures do
      expect(rendered_component).to have_no_css("[data-controller~='sortable-lists--list']")
      expect(rendered_component).to have_no_sortable_item
    end
  end

  context "with a vote-sorted agenda" do
    let(:meeting) { create(:meeting, project:, agenda_sorting_mode: :vote_based) }

    it "accepts drops but leaves its items unsortable", :aggregate_failures do
      expect(rendered_component).to have_css(".Box[data-controller~='sortable-lists--list']")
      expect(rendered_component).to have_sortable_item(meeting_section, type: "meeting_section")
      agenda_items.each { |item| expect(rendered_component).to have_no_sortable_item(item) }
      expect(rendered_component).to have_no_css(".op-meeting-agenda-item .DragHandle")
    end
  end
end
