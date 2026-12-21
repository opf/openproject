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

RSpec.describe WorkPackages::ActivitiesTab::Journals::ItemComponent::Show, type: :component do
  shared_let(:project) { create(:project) }
  shared_let(:author) { create(:user) }
  shared_let(:work_package) { create(:work_package, project:, author:) }

  let(:permissions) { %i[view_work_packages] }
  let(:user) { create(:user, member_with_permissions: { project => permissions }) }
  let(:journal) do
    create(:work_package_journal, journable: work_package, user: author, notes: "A comment", version: 2)
  end

  let(:comment_audience) { WorkPackages::CommentAudiences.default }

  current_user { user }

  before do
    allow(WorkPackages::CommentAudiences).to receive(:of).with(journal).and_return(comment_audience)
    render_inline(described_class.new(journal:, filter: :all, grouped_emoji_reactions: {}))
  end

  it "does not offer reactions without comment permission" do
    expect(page).to have_no_test_selector("add-reactions-button")
  end

  context "with a comment for an audience that adds details" do
    let(:comment_audience) { instance_double(WorkPackages::CommentAudience, comment_details:) }
    let(:comment_details) do
      Primer::Beta::Text.new(test_selector: "letter-details").with_content("Posted to the requester")
    end

    it "shows them above the comment" do
      expect(page).to have_test_selector("letter-details", text: "Posted to the requester")
      expect(page.text).to match(/Posted to the requester.*A comment/m)
    end
  end

  context "with comment permission" do
    let(:permissions) { %i[view_work_packages add_work_package_comments] }

    it "offers reactions" do
      expect(page).to have_test_selector("add-reactions-button")
    end
  end
end
