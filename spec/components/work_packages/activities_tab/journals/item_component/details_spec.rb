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

RSpec.describe WorkPackages::ActivitiesTab::Journals::ItemComponent::Details, type: :component do
  shared_let(:user) { create(:user) }
  shared_let(:work_package) { create(:work_package) }

  let(:journal) { build_stubbed(:work_package_journal, journable: work_package, user:, version: 2) }
  let(:sorting) { "asc" }
  let(:audiences) { {} }

  subject(:component) do
    described_class.new(journal:, filter: WorkPackages::ActivitiesTab::Filters::ALL)
  end

  before do
    create(:user_preference, user:, others: { comments_sorting: sorting })
    login_as(user)

    allow(journal).to receive(:details).and_return(details)
    rendered.each { |detail, text| allow(journal).to receive(:render_detail).with(detail).and_return(text) }
    allow(WorkPackages::CommentAudiences).to receive(:find).and_wrap_original do |original, key|
      audiences.fetch(key) { original.call(key) }
    end

    render_inline(component)
  end

  context "with a detail that renders" do
    let(:details) { { "subject" => ["Old", "New"] } }
    let(:rendered) { { ["subject", ["Old", "New"]] => "Subject changed from Old to New" } }

    it "renders the change" do
      expect(page).to have_text("Subject changed from Old to New")
    end

    it "heads the change with its author and time" do
      expect(page).to have_css("[data-test-selector='op-journal-details-header']")
    end
  end

  context "for the initial journal" do
    let(:journal) { build_stubbed(:work_package_journal, journable: work_package, user:, version: 1) }
    let(:details) { { "subject" => [nil, "Initial subject"] } }
    let(:rendered) { { ["subject", [nil, "Initial subject"]] => "Subject set to Initial subject" } }

    it "renders the creation header without listing creation attributes" do
      expect(page).to have_css("[data-test-selector='op-journal-details-header']", text: user.name)
      expect(page).to have_text(I18n.t("activities.work_packages.activity_tab.created_on"))
      expect(page).to have_no_css("[data-test-selector='op-journal-detail-description']")
    end
  end

  # A formatter that renders nothing leaves the entry with no change to show, so
  # a header would announce an author and a time above an empty entry.
  context "when every detail renders blank" do
    let(:details) { { "type_id" => [1, 2] } }
    let(:rendered) { { ["type_id", [1, 2]] => nil } }

    it "renders no header" do
      expect(page).to have_no_css("[data-test-selector='op-journal-details-header']")
    end

    it "renders no change" do
      expect(page).to have_no_css("[data-test-selector='op-journal-detail-description']")
    end
  end

  context "for the creation entry" do
    let(:journal) { build_stubbed(:work_package_journal, journable: work_package, user:, version: 1) }
    let(:cause) { { "type" => "forum_message", "message_id" => 1 } }
    let(:details) { { "subject" => [nil, "New"], cause: [nil, cause] } }
    let(:rendered) do
      { ["subject", [nil, "New"]] => "Subject set to New", [:cause, [nil, cause]] => "Created from forum message" }
    end

    it "shows its cause but not the initial state it was created with", :aggregate_failures do
      expect(page).to have_text("Created from forum message")
      expect(page).to have_no_text("Subject set to New")
    end

    context "with the newest activity first" do
      let(:sorting) { "desc" }

      it "still shows its cause" do
        expect(page).to have_text("Created from forum message")
      end
    end

    context "with read-only attributes written at creation" do
      let(:cause) { { "type" => "default_attribute_written" } }
      let(:rendered) do
        { ["subject", [nil, "New"]] => "Subject set to New", [:cause, [nil, cause]] => "Read-only attributes written" }
      end

      it "does not present writing them as a change" do
        expect(page).to have_no_text("Read-only attributes written")
      end
    end

    context "without a cause" do
      let(:details) { { "subject" => [nil, "New"] } }
      let(:rendered) { { ["subject", [nil, "New"]] => "Subject set to New" } }

      it "shows no change" do
        expect(page).to have_no_text("Subject set to New")
      end
    end
  end

  context "for a change of the work package" do
    let(:details) { { subject: %w[Old New] } }
    let(:rendered) { { [:subject, %w[Old New]] => "Subject changed" } }

    it "marks it, so that polling refreshes the work package" do
      expect(page).to have_css("[data-work-package-change]", text: "Subject changed")
      expect(page).to have_css("[data-journal-with-changeset-updated-at]")
    end
  end

  context "for the delivery of a comment" do
    let(:cause) { { "type" => "comment_delivery", "audience" => "letter", "journal_id" => 1, "status" => "failed" } }
    let(:journal) { build_stubbed(:work_package_journal, journable: work_package, user: User.system, version: 3, cause:) }
    let(:details) { { cause: [nil, cause] } }
    let(:rendered) { { [:cause, [nil, cause]] => "Letter not sent" } }
    let(:audiences) { { "letter" => instance_double(WorkPackages::CommentAudience, recorded_delivery: delivery) } }
    let(:delivery) { WorkPackages::CommentDelivery.new(state: :failed, label: "Letter not sent", icon: :alert) }

    it "shows the icon of the delivery instead of the avatar" do
      expect(page).to have_test_selector("op-journal-delivery-icon")
      expect(page).to have_css(".octicon-alert[aria-label='Letter not sent']")
      expect(page).to have_no_css("opce-principal")
    end

    it "isn't marked as a change of the work package" do
      expect(page).to have_no_css("[data-work-package-change]")
      expect(page).to have_no_css("[data-journal-with-changeset-updated-at]")
    end

    context "when its audience is gone" do
      let(:audiences) { { "letter" => nil } }

      it "shows the usual icon and avatar" do
        expect(page).to have_no_test_selector("op-journal-delivery-icon")
        expect(page).to have_css(".octicon-diff-modified")
        expect(page).to have_css("opce-principal")
      end
    end
  end
end
