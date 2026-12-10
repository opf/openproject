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

RSpec.describe WorkPackages::ActivitiesTab::Journals::NewComponent, type: :component, with_ee: %i[internal_comments] do
  subject(:rendered_component) do
    render_inline(described_class.new(work_package:, filter: :all, last_server_timestamp: Time.current))
  end

  let(:project) { create(:project, enabled_internal_comments: true) }
  let(:work_package) { create(:work_package, project:) }
  let(:user) do
    create(:user, member_with_permissions: { project => %i[view_work_packages add_work_package_comments add_internal_comments] })
  end
  let(:channel) do
    instance_double(WorkPackages::CommentChannel,
                    key: "letter",
                    label: "Send by letter",
                    description: "Visible here and posted to the requester.",
                    icon: :mail,
                    confirmation_title: "Send this comment by letter?",
                    confirmation_description: "Everyone gets a letter.",
                    confirmation_button_text: "Send letter")
  end

  before do
    allow(User).to receive(:current).and_return(user)
    allow(WorkPackages::CommentChannels).to receive(:available_for).with(work_package:, user:).and_return([channel])
  end

  it "names the audience menu by the selected audience" do
    rendered_component

    expect(page).to have_test_selector("op-work-package-journal-comment-audience-button", text: "Regular comment")
    expect(page).to have_no_css("[data-test-selector='op-work-package-journal-comment-audience-button'][aria-label]")
  end

  it "explains each audience in the menu" do
    rendered_component

    expect(page).to have_css(".ActionListItem-description",
                             text: "Add a comment visible to everyone who can see this work package.", visible: :all)
    expect(page).to have_css(".ActionListItem-description",
                             text: 'Add a comment visible only to the roles with the "View internal comments" permission.',
                             visible: :all)
    expect(page).to have_css(".ActionListItem-description", text: "Visible here and posted to the requester.", visible: :all)
  end

  it "marks the icons the menu button shows" do
    rendered_component

    expect(page).to have_css("svg[data-work-packages--activities-tab--comment-audience-target='menuIcon']", count: 1)
    expect(page).to have_css("svg[data-work-packages--activities-tab--comment-audience-target='audienceIcon']",
                             count: 3, visible: :all)
  end

  it "asks with the wording of each audience that leaves an internal comment" do
    rendered_component

    expect(page).to have_test_selector("op-work-package-internal-comment-confirmation-dialog",
                                       text: "Make this comment public?", visible: :all)
    expect(page).to have_test_selector("op-work-package-comment-confirmation-dialog-letter",
                                       text: "Send this comment by letter?", visible: :all)
    expect(page).to have_css("dialog[data-audience='letter']", text: "Send letter", visible: :all)
    expect(page).to have_no_css("dialog[data-audience='internal']", visible: :all)
  end
end
