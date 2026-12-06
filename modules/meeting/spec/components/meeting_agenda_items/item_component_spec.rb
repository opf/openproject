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

RSpec.describe MeetingAgendaItems::ItemComponent, type: :component do
  shared_let(:project) { create(:project, enabled_module_names: %w[meetings]) }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] })
  end

  current_user { user }

  describe "sortable wiring" do
    let(:meeting) { create(:meeting, project:) }
    let(:meeting_section) { create(:meeting_section, meeting:) }
    let!(:meeting_agenda_item) { create(:meeting_agenda_item, meeting:, meeting_section:, title: "Test item") }
    let!(:other_item) { create(:meeting_agenda_item, meeting:, meeting_section:) }
    let(:presentation_mode) { false }
    let(:state) { :show }

    subject(:rendered_component) do
      render_inline(described_class.new(meeting_agenda_item:, presentation_mode:, state:))
      page
    end

    it "wires the row as the item, with the drag handle inside", :aggregate_failures do
      expect(rendered_component)
        .to have_sortable_item(meeting_agenda_item, type: "meeting_agenda_item", label: "Test item", count: 1) do |item|
        expect(item.tag_name).to eq("li")
        expect(item[:id]).to eq("meeting-agenda-item-#{meeting_agenda_item.id}")
        expect(item[:class]).to include("Box-row")
        expect(item).to have_css(".DragHandle[data-sortable-lists--item-target='handle']")
      end
      expect(rendered_component).to have_no_css("[data-sortable-lists--item-mobility-value]")
    end

    context "when it is edited" do
      let(:state) { :edit }

      it "keeps the row as an anchor that does not move, holding the open editor" do
        expect(rendered_component)
          .to have_css("li#meeting-agenda-item-#{meeting_agenda_item.id}[data-sortable-lists--item-mobility-value='fixed'] " \
                       "> [data-meetings--agenda-target='editor']")
      end
    end

    it_behaves_like "offers the shared move items"

    context "as the only item of its section" do
      let!(:other_item) { nil }

      it_behaves_like "offers no move items"
    end

    context "in presentation mode" do
      let(:presentation_mode) { true }

      it "emits no sortable data", :aggregate_failures do
        expect(rendered_component).to have_no_sortable_item
        expect(rendered_component).to have_no_css(".DragHandle")
      end

      it_behaves_like "offers no move items"
    end

    context "in a vote-sorted agenda" do
      let(:meeting) { create(:meeting, project:, agenda_sorting_mode: :vote_based) }

      it "emits no sortable data" do
        expect(rendered_component).to have_no_sortable_item
      end

      it_behaves_like "offers no move items"
    end

    context "for a viewer" do
      current_user { create(:user, member_with_permissions: { project => %i[view_meetings] }) }

      it "emits no sortable data" do
        expect(rendered_component).to have_no_sortable_item
      end
    end
  end
end
