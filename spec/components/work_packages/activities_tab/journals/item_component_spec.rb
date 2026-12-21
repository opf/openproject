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

# Minimal wrapper to test SharedHelpers#journal_created_at_formatted_time
# without the routing dependencies of the full ItemComponent template.
class JournalCreatedAtFormattedTimeTestComponent < ApplicationComponent
  include ApplicationHelper
  include WorkPackages::ActivitiesTab::SharedHelpers

  def initialize(journal)
    super(nil)
    @journal = journal
  end

  def call
    journal_created_at_formatted_time(@journal)
  end
end

RSpec.describe WorkPackages::ActivitiesTab::Journals::ItemComponent, type: :component do
  include Redmine::I18n

  describe "activity anchor link date" do
    let(:created_at) { 3.days.ago.beginning_of_minute }
    let(:updated_at) { 1.day.ago.beginning_of_minute }
    let(:journal) { build_stubbed(:work_package_journal, created_at:, updated_at:) }

    context "when a journal has been edited (updated_at differs from created_at)" do
      it "shows created_at rather than updated_at in the header link" do
        expect(format_time(created_at)).not_to eq(format_time(updated_at))

        render_inline(JournalCreatedAtFormattedTimeTestComponent.new(journal))

        expect(page).to have_text(format_time(created_at))
        expect(page).to have_no_text(format_time(updated_at))
      end
    end
  end

  describe "journal state" do
    shared_let(:user) { create(:user) }
    shared_let(:other_user) { create(:user) }
    shared_let(:work_package) { create(:work_package, author: user) }

    let(:journal) do
      create(:work_package_journal, journable: work_package, user:, notes: "A comment", version: 2)
    end

    current_user { user }

    subject(:rendered_component) do
      notification
      render_inline(
        described_class.new(
          journal:,
          filter: WorkPackages::ActivitiesTab::Filters::ALL,
          grouped_emoji_reactions: {}
        )
      )
    end

    context "with an unread notification for the current user" do
      let(:notification) do
        create(:notification, recipient: user, resource: work_package, journal:, reason: :mentioned)
      end

      it "renders the notification marker" do
        rendered_component

        expect(page).to have_test_selector("op-journal-unread-notification")
      end
    end

    context "with a read notification for the current user" do
      let(:notification) do
        create(:notification, recipient: user, resource: work_package, journal:, reason: :mentioned, read_ian: true)
      end

      it "does not render the notification marker" do
        rendered_component

        expect(page).to have_no_test_selector("op-journal-unread-notification")
      end
    end

    context "with an unread notification for another user" do
      let(:notification) do
        create(:notification, recipient: other_user, resource: work_package, journal:, reason: :mentioned)
      end

      it "does not render the notification marker" do
        rendered_component

        expect(page).to have_no_test_selector("op-journal-unread-notification")
      end
    end

    context "with an internal comment" do
      let(:journal) do
        create(:work_package_journal, journable: work_package, user:, notes: "Internal comment", audience: :internal, version: 2)
      end

      let(:notification) { nil }

      it "renders the internal-comment state" do
        rendered_component

        expect(page).to have_test_selector("op-journal-internal-icon")
        expect(page).to have_css(".work-packages-activities-tab-journals-item-component--container__internal-comment")
        expect(page).to have_css(".work-packages-activities-tab-journals-item-component--header__internal-comment")
        expect(page).to have_css(".work-packages-activities-tab-journals-item-component--journal-notes-body__internal-comment")
      end
    end

    context "with a comment posted to an audience outside of OpenProject" do
      let(:notification) { nil }
      let(:audience) do
        instance_double(WorkPackages::CommentAudience,
                        key: "letter", label: "Letter", icon: :mail, highlight: :external, delivery:, comment_details: nil)
      end
      let(:delivery) { nil }

      before do
        allow(WorkPackages::CommentAudiences).to receive(:of).with(journal).and_return(audience)
      end

      it "renders the external-comment state" do
        rendered_component

        expect(page).to have_test_selector("op-journal-letter-icon")
        expect(page).to have_css("[aria-label='Letter']")
        expect(page).to have_css(".work-packages-activities-tab-journals-item-component--container__external-comment")
        expect(page).to have_css(".work-packages-activities-tab-journals-item-component--header__external-comment")
        expect(page).to have_css(".work-packages-activities-tab-journals-item-component--journal-notes-body__external-comment")
        expect(page).to have_no_css("[class*='__internal-comment']")
      end

      context "when the comment was delivered" do
        let(:delivery) { WorkPackages::CommentDelivery.new(state: :delivered, label: "Sent by letter", icon: :mail) }

        it "shows the delivery instead of the audience icon" do
          rendered_component

          expect(page).to have_test_selector("op-journal-delivered-icon")
          expect(page).to have_no_test_selector("op-journal-letter-icon")
          expect(page).to have_css("[aria-label='Sent by letter']")
          expect(page).to have_css("tool-tip[for='op-journal-#{journal.id}-delivery']", text: "Sent by letter", visible: :all)
        end
      end

      context "when the comment could not be delivered" do
        let(:delivery) do
          WorkPackages::CommentDelivery.new(state: :failed, label: "Letter lost", icon: :alert, reason: "No such street.")
        end

        it "shows the failure and its reason on the icon" do
          rendered_component

          expect(page).to have_css("[aria-label='Letter lost. No such street.'].color-fg-danger")
          expect(page).to have_css("tool-tip", text: "Letter lost. No such street.", visible: :all)
        end
      end
    end

    context "with a regular comment" do
      let(:notification) { nil }

      it "renders no audience icon or highlight" do
        rendered_component

        expect(page).to have_no_test_selector("op-journal-regular-icon")
        expect(page).to have_no_css("[class*='__internal-comment'], [class*='__external-comment']")
      end
    end

    context "with a retracted journal" do
      let!(:previous_journal) do
        create(:work_package_journal, journable: work_package, user:, notes: "A comment", version: 2)
      end

      let(:journal) do
        create(:work_package_journal, journable: work_package, user:, notes: "", version: 3)
      end

      let(:notification) { nil }

      it "renders the retracted state" do
        rendered_component

        expect(page).to have_text(I18n.t(:"journals.changes_retracted"))
      end
    end

    context "with a comment retraction cause" do
      let(:journal) do
        create(:work_package_journal, journable: work_package, user:, notes: "", version: 2,
                                      cause: Journal::CausedByCommentRetraction.new.to_hash)
      end

      let(:notification) { nil }

      it "renders the retraction as a detail instead of a comment" do
        rendered_component

        expect(page).to have_no_test_selector("op-journal-notes-body")
        expect(page).to have_no_text(I18n.t(:"journals.changes_retracted"))
        expect(page).to have_text(I18n.t("journals.caused_changes.comment_retracted"))
      end
    end

    context "with a comment delivery cause" do
      let(:journal) do
        create(:work_package_journal, journable: work_package, user: User.system, notes: "", version: 2,
                                      cause: Journal::CausedByCommentDelivery.new(audience: "letter", journal_id: 1,
                                                                                  status: "failed").to_hash)
      end
      let(:letter) { instance_double(WorkPackages::CommentAudience, recorded_delivery: delivery) }
      let(:delivery) { WorkPackages::CommentDelivery.new(state: :failed, label: "Letter not sent", icon: :alert) }
      let(:notification) { nil }

      before do
        allow(WorkPackages::CommentAudiences).to receive(:find).and_call_original
        allow(WorkPackages::CommentAudiences).to receive(:find).with("letter").and_return(letter)
      end

      it "renders the delivery as a detail instead of a comment" do
        rendered_component

        expect(page).to have_no_test_selector("op-journal-notes-body")
        expect(page).to have_text("Letter not sent")
      end
    end
  end
end
