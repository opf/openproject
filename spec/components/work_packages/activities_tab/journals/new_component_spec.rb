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
    create(:user, member_with_permissions: { project => permissions })
  end
  let(:permissions) { %i[view_work_packages add_work_package_comments add_internal_comments] }
  let(:letter) do
    instance_double(WorkPackages::CommentAudience,
                    key: "letter",
                    label: "Send by letter",
                    description: "Visible here and posted to the requester.",
                    icon: :mail,
                    internal?: false,
                    highlight: :external,
                    help_url: "https://example.com/letters",
                    composer_details: Primer::Beta::Text.new.with_content("Posted to the requester"),
                    confirmation: WorkPackages::CommentAudience::Confirmation.new(
                      title: "Send this comment by letter?",
                      description: "Everyone gets a letter.",
                      button_text: "Send letter"
                    ))
  end

  before do
    allow(User).to receive(:current).and_return(user)
    allow(WorkPackages::CommentAudiences).to receive(:available_for).and_wrap_original do |original, **args|
      original.call(**args) + [letter]
    end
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

  it "highlights the editor as each audience asks" do
    rendered_component

    expect(page).to have_css("[data-audience='internal'][data-highlight-class$='__internal-comment']", visible: :all)
    expect(page).to have_css("[data-audience='letter'][data-highlight-class$='__external-comment']", visible: :all)
  end

  it "links the help of each audience that has one" do
    rendered_component

    learn_more_link = "[data-work-packages--activities-tab--comment-audience-target='learnMoreLink']"

    expect(page).to have_css("#{learn_more_link}[data-audience='internal']", text: "Learn more", visible: :all)
    expect(page).to have_css("#{learn_more_link}[data-audience='letter'] a[href='https://example.com/letters']", visible: :all)
    expect(page).to have_no_css("#{learn_more_link}[data-audience='regular']", visible: :all)
  end

  it "asks with the wording of each audience that leaves an internal comment" do
    rendered_component

    expect(page).to have_test_selector("op-work-package-comment-confirmation-dialog-regular",
                                       text: "Make this comment public?", visible: :all)
    expect(page).to have_test_selector("op-work-package-comment-confirmation-dialog-letter",
                                       text: "Send this comment by letter?", visible: :all)
    expect(page).to have_test_selector("op-work-package-comment-confirmation-dialog-letter",
                                       text: "Send letter", visible: :all)
    expect(page).to have_no_test_selector("op-work-package-comment-confirmation-dialog-internal", visible: :all)
  end

  it "shows the details of each audience that has some, hidden until it's picked" do
    rendered_component

    details = "[data-work-packages--activities-tab--comment-audience-target='details']"

    expect(page).to have_css("#{details}[data-audience='letter'].d-none", text: "Posted to the requester", visible: :all)
    expect(page).to have_css(details, count: 1, visible: :all)
  end

  context "when the user can't write internal comments" do
    let(:permissions) { %i[view_work_packages add_work_package_comments] }

    it "offers the other audiences and asks for no confirmation" do
      rendered_component

      expect(page).to have_no_test_selector("op-work-package-journal-comment-audience-internal", visible: :all)
      expect(page).to have_test_selector("op-work-package-journal-comment-audience-letter", visible: :all)
      expect(page).to have_no_css("dialog[data-audience]", visible: :all)
    end
  end
end
