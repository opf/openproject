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

RSpec.describe WikiPages::DeleteService, type: :model do
  let(:project) { create(:project) }
  let(:user) { create(:user, member_with_permissions: { project => %i[edit_wiki_pages manage_wiki] }) }
  let(:wiki) { create(:wiki, project:) }
  let(:wiki_page) { create(:wiki_page, wiki:) }
  let(:todo) { "nullify" }
  let(:reassign_to_id) { nil }

  subject(:call) do
    described_class
      .new(user:, model: wiki_page)
      .call(todo:, reassign_to_id:)
  end

  context "when nullifying descendants" do
    let!(:child) { create(:wiki_page, wiki:, parent: wiki_page) }

    it "removes the page and retains its child as a root page" do
      expect(call).to be_success
      expect(WikiPage).not_to exist(wiki_page.id)
      expect(child.reload.parent).to be_nil
    end
  end

  context "when destroying descendants" do
    let(:todo) { "destroy" }
    let!(:child) { create(:wiki_page, wiki:, parent: wiki_page) }

    it "removes the page and all descendants" do
      expect(call).to be_success
      expect(WikiPage.where(id: [wiki_page.id, child.id])).to be_empty
    end
  end

  context "when reassigning children" do
    let(:todo) { "reassign" }
    let!(:child) { create(:wiki_page, wiki:, parent: wiki_page) }
    let!(:new_parent) { create(:wiki_page, wiki:) }
    let(:reassign_to_id) { new_parent.id }

    it "moves direct children to the requested parent" do
      expect(call).to be_success
      expect(child.reload.parent).to eq(new_parent)
    end
  end
end
