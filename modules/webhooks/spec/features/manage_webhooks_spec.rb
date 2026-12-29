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

RSpec.describe "Manage webhooks through UI", :js do
  include Components::Autocompleter::NgSelectAutocompleteHelpers

  before do
    login_as user
  end

  context "as regular user" do
    let(:user) { create(:user) }

    it "forbids accessing the webhooks management view" do
      visit admin_outgoing_webhooks_path
      expect(page).to have_text "[Error 403]"
    end
  end

  context "as admin" do
    let(:user) { create(:admin) }
    let!(:project) { create(:project) }

    it "allows the management flow" do
      visit admin_outgoing_webhooks_path
      expect(page).to have_text I18n.t("webhooks.outgoing.no_results_table")

      click_link href: new_admin_outgoing_webhook_path

      # Fill in elements
      fill_in "webhook_name", with: "My webhook"
      fill_in "webhook_url", with: "http://example.org"

      # Check one event
      find('input[type="checkbox"][value="work_package:created"]').check

      # Create
      click_on "Create"

      #
      # 1st webhook created
      #

      expect_flash(message: I18n.t(:notice_successful_create))
      webhook = Webhooks::Webhook.last
      expect(webhook.event_names).to eq %w(work_package:created)
      expect(webhook.all_projects).to be_truthy

      within_test_selector("webhook-row-#{webhook.id}") do
        expect(page).to have_css(".name", text: "My webhook")
        expect(page).to have_css(".enabled svg.octicon-check")
        expect(page).to have_css(".selected_projects", text: "All projects")
        expect(page).to have_css(".events", text: "Work packages")
      end

      # Edit this webhook
      within_test_selector("webhook-row-#{webhook.id}") do
        click_on accessible_name: I18n.t(:label_more)
      end
      click_on I18n.t(:button_edit)

      # Check the other event
      find('input[type="checkbox"][value="work_package:created"]').uncheck
      find('input[type="checkbox"][value="work_package:updated"]').check

      # Select a subset of projects
      expect(page).to have_no_test_selector("webhook-selected-projects")
      choose I18n.t("webhooks.outgoing.form.project_ids.selected")
      select_autocomplete find_test_selector("webhook-selected-projects"),
                          query: project.name,
                          results_selector: "body"

      click_on "Save"
      expect_flash(message: I18n.t(:notice_successful_update))
      webhook = Webhooks::Webhook.last
      expect(page).to have_test_selector("webhook-row-#{webhook.id}", text: "My webhook")
      expect(webhook.event_names).to eq %w(work_package:updated)
      expect(webhook.projects.all).to eq [project]
      expect(webhook.all_projects).to be_falsey

      # Delete webhook
      within_test_selector("webhook-row-#{webhook.id}") do
        click_on accessible_name: I18n.t(:label_more)
      end
      accept_confirm do
        click_on I18n.t(:button_delete)
      end

      expect_flash(message: I18n.t(:notice_successful_delete))
      expect(page).to have_text I18n.t("webhooks.outgoing.no_results_table")
    end

    context "when validation fails" do
      it "keeps the selected events on create" do
        visit new_admin_outgoing_webhook_path

        fill_in "webhook_url", with: "http://example.org"
        find('input[type="checkbox"][value="work_package:created"]').check
        click_on "Create"

        expect(page).to have_text "Name can't be blank"
        expect(page).to have_checked_field(type: "checkbox", with: "work_package:created")
        expect(page).to have_unchecked_field(type: "checkbox", with: "work_package:updated")
      end

      it "keeps the newly selected events on edit" do
        webhook = create(:webhook, name: "testing", event_names: %w(work_package:created))

        visit edit_admin_outgoing_webhook_path(webhook)

        fill_in "webhook_name", with: ""
        find('input[type="checkbox"][value="work_package:created"]').uncheck
        find('input[type="checkbox"][value="work_package:updated"]').check
        click_on "Save"

        expect(page).to have_text "Name can't be blank"
        expect(page).to have_unchecked_field(type: "checkbox", with: "work_package:created")
        expect(page).to have_checked_field(type: "checkbox", with: "work_package:updated")
        expect(webhook.reload.event_names).to eq %w(work_package:created)
      end
    end

    context "with existing webhook" do
      let!(:webhook) { create(:webhook, name: "testing") }
      let!(:log) { create(:webhook_log, response_headers: { test: :foo }, webhook:) }

      it "shows the delivery" do
        visit admin_outgoing_webhooks_path
        click_on "testing"

        expect(page).to have_css(".on-off-status.-enabled")
        expect(page).to have_css(".event_name", text: "foo")
        expect(page).to have_css(".response_code", text: "200")

        # Open dialog
        find(".response_body").click_on "Show"

        within_dialog "Response" do
          expect(page).to have_css("#{test_selector('webhook-delivery-response-headers')} strong", text: "test")
          expect(page).to have_test_selector("webhook-delivery-response-body", text: log.response_body)
        end
      end

      context "with multiple logs" do
        let!(:log2) { create(:webhook_log, response_body: "This is the second log", webhook:) }
        let!(:log3) { create(:webhook_log, response_body: "This is the third log", webhook:) }

        it "shows the response of the log being clicked" do
          visit admin_outgoing_webhook_path(webhook)

          [log, log2, log3].each do |matching_log|
            within_test_selector("webhook-delivery-row-#{matching_log.id}") do
              find(".response_body").click_on "Show"
            end

            within_dialog "Response" do
              expect(page).to have_test_selector("webhook-delivery-response-body", text: matching_log.response_body)
              click_button "Close"
            end

            expect(page).to have_no_dialog "Response"
          end
        end
      end
    end
  end
end
