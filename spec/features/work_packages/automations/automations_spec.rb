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

RSpec.describe "Automations", :js, with_ee: %i[custom_actions] do
  include Components::Autocompleter::NgSelectAutocompleteHelpers

  shared_let(:admin) { create(:admin) }

  shared_let(:permissions) { %i(view_work_packages edit_work_packages move_work_packages work_package_assigned) }
  shared_let(:role) { create(:project_role, permissions:) }
  shared_let(:other_role) { create(:project_role, permissions:) }
  shared_let(:project) { create(:project, name: "This project") }
  shared_let(:other_project) { create(:project, name: "Other project") }
  shared_let(:user) do
    create(:user,
           firstname: "A",
           lastname: "User",
           member_with_roles: { project => [role], other_project => [role] })
  end
  shared_let(:other_member_user) do
    create(:user,
           firstname: "Other member",
           lastname: "User",
           member_with_roles: { project => role })
  end

  let!(:work_package) do
    create(:work_package,
           project:,
           assigned_to: user,
           priority: default_priority,
           status: default_status)
  end

  let(:wp_page) { Pages::FullWorkPackage.new(work_package) }
  let(:default_priority) do
    create(:default_priority, name: "Normal")
  end
  let!(:immediate_priority) do
    create(:issue_priority,
           name: "At once",
           position: IssuePriority.maximum(:position) + 1)
  end
  let(:default_status) do
    create(:default_status, name: "Default status")
  end
  let(:closed_status) do
    create(:closed_status, name: "Closed")
  end
  let(:rejected_status) do
    create(:closed_status, name: "Rejected")
  end
  let(:other_type) do
    type = create(:type)

    other_project.project_types.create!(type:)

    type
  end
  let!(:workflows) do
    create(:workflow,
           old_status: default_status,
           new_status: closed_status,
           role:,
           type: work_package.type)

    create(:workflow,
           new_status: default_status,
           old_status: closed_status,
           role:,
           type: work_package.type)
    create(:workflow,
           old_status: default_status,
           new_status: rejected_status,
           role:,
           type: work_package.type)
    create(:workflow,
           old_status: rejected_status,
           new_status: default_status,
           role:,
           type: other_type)
  end
  let!(:list_custom_field) do
    cf = create(:list_wp_custom_field, multi_value: true)

    work_package.type.default_variant.custom_fields = [cf]

    cf
  end
  let!(:int_custom_field) do
    create(:integer_wp_custom_field)
  end
  let(:selected_list_custom_field_options) do
    [list_custom_field.custom_options.first, list_custom_field.custom_options.last]
  end
  let!(:date_custom_field) do
    cf = create(:date_wp_custom_field)

    other_type.default_variant.custom_fields = [cf]

    cf
  end
  let!(:multi_user_custom_field) do
    create(:multi_user_wp_custom_field).tap do |cf|
      work_package.type.default_variant.custom_field_ids |= [cf.id]
    end
  end
  let(:index_ca_page) { Pages::Admin::Automations::Index.new }
  let(:activity_tab) { Components::WorkPackages::Activities.new(work_package) }

  before do
    login_as admin
  end

  # this big spec just has a different expectation when primerized_work_package_activities is enabled for the very last part
  # where the a different expectation banner would be expected
  # IMO not worth the extra computation time for the intermediate state when the feature flag is active
  it "viewing workflow buttons" do
    # create custom action 'Unassign'
    index_ca_page.visit!

    new_ca_page = index_ca_page.new

    new_ca_page.expect_trigger_options(
      "Button press",
      Automations::Triggers::StatusReportReceived.human_name,
      Automations::Triggers::StatusReportUpdated.human_name
    )

    new_ca_page.set_trigger(Automations::Triggers::StatusReportReceived.human_name)
    expect(page).to have_no_field("Button label")
    new_ca_page.set_trigger("Button press")
    expect(page).to have_field("Button label", disabled: false)

    new_ca_page.set_name("Unassign")
    new_ca_page.set_button_label("Unassign")
    new_ca_page.set_description("Removes the assignee")
    new_ca_page.add_action("Assignee", "-")
    new_ca_page.expect_action("assigned_to", nil)

    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Unassign")

    unassign = Automation.last
    expect(unassign.actions.length).to eq(1)
    expect(unassign.conditions.length).to eq(0)

    # create custom action 'Close'

    new_ca_page = index_ca_page.new

    new_ca_page.set_name("Close")
    new_ca_page.set_button_label("Close")

    new_ca_page.add_action("Status", "Close")
    new_ca_page.expect_action("status", closed_status.id)

    new_ca_page.set_condition("Role", role.name)
    new_ca_page.expect_selected_option role.name

    new_ca_page.set_condition("Status", [default_status.name, rejected_status.name])
    new_ca_page.expect_selected_option default_status.name
    new_ca_page.expect_selected_option rejected_status.name

    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Unassign", "Close")

    close = Automation.last
    expect(close.actions.length).to eq(1)
    expect(close.conditions.length).to eq(2)

    # create custom action 'Escalate'

    new_ca_page = index_ca_page.new
    new_ca_page.set_name("Escalate")
    new_ca_page.set_button_label("Escalate")
    new_ca_page.add_action("Priority", immediate_priority.name)
    new_ca_page.expect_action("priority", immediate_priority.id)

    new_ca_page.add_action("Notify", other_member_user.name)

    new_ca_page.expect_selected_option other_member_user.name
    new_ca_page.add_action(list_custom_field.name, selected_list_custom_field_options.map(&:name))

    new_ca_page.expect_selected_option "A"
    new_ca_page.expect_selected_option "G"

    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Unassign", "Close", "Escalate")

    escalate = Automation.last
    expect(escalate.actions.length).to eq(3)
    expect(escalate.conditions.length).to eq(0)

    # create custom action 'Reset'

    new_ca_page = index_ca_page.new

    new_ca_page.set_name("Reset")
    new_ca_page.set_button_label("Reset")

    new_ca_page.add_action("Priority", default_priority.name)
    new_ca_page.expect_action("priority", default_priority.id)

    new_ca_page.add_action("Status", default_status.name)
    new_ca_page.expect_action("status", default_status.id)

    new_ca_page.add_action("Assignee", user.name)
    new_ca_page.expect_action("assigned_to", user.id)

    # This custom field is not applicable
    new_ca_page.add_action(int_custom_field.name, "1")
    new_ca_page.expect_action(int_custom_field.attribute_name, "1")

    new_ca_page.set_condition("Status", closed_status.name)
    new_ca_page.expect_selected_option closed_status.name

    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Unassign", "Close", "Escalate", "Reset")

    reset = Automation.last
    expect(reset.actions.length).to eq(4)
    expect(reset.conditions.length).to eq(1)

    # create custom action 'Other roles action'

    new_ca_page = index_ca_page.new

    new_ca_page.set_name("Other roles action")
    new_ca_page.set_button_label("Other roles action")

    new_ca_page.add_action("Status", default_status.name)
    new_ca_page.expect_action("status", default_status.id)

    new_ca_page.set_condition("Role", other_role.name)
    new_ca_page.expect_selected_option other_role.name
    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Unassign", "Close", "Escalate", "Reset", "Other roles action")

    other_roles_action = Automation.last
    expect(other_roles_action.actions.length).to eq(1)
    expect(other_roles_action.conditions.length).to eq(1)

    # create custom action 'Move project'

    new_ca_page = index_ca_page.new

    retry_block do
      new_ca_page.set_name("Move project")
      new_ca_page.set_button_label("Move project")
      # Add date custom action which has a different admin layout

      select date_custom_field.name, from: "Add action"
      select "on", from: date_custom_field.name

      date = (Date.current + 5.days)
      find("#automation_actions_custom_field_#{date_custom_field.id}_visible").click
      datepicker = Components::Datepicker.new "body"
      datepicker.set_date date

      new_ca_page.add_action("Type", other_type.name)
      new_ca_page.expect_action("type", other_type.id)

      new_ca_page.add_action("Project", other_project.name)
      new_ca_page.expect_action("project", other_project.id)

      new_ca_page.set_condition("Project", project.name)
      new_ca_page.expect_selected_option project.name
    end

    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Unassign", "Close", "Escalate", "Reset", "Other roles action", "Move project")

    move_project = Automation.last
    expect(move_project.actions.length).to eq(3)
    expect(move_project.conditions.length).to eq(1)

    # use custom actions
    login_as(user)

    wp_page.visit!

    wp_page.expect_automation("Unassign")
    wp_page.expect_automation("Close")
    wp_page.expect_automation("Escalate")
    wp_page.expect_automation("Move project")
    wp_page.expect_no_automation("Reset")
    wp_page.expect_no_automation("Other roles action")
    wp_page.expect_automation_order("Unassign", "Close", "Escalate", "Move project")

    within(".custom-actions") do
      expect(page)
        .to have_button("Unassign", accessible_description: "Removes the assignee")
    end

    wp_page.click_automation("Unassign")
    wp_page.expect_attributes assignee: "-"
    activity_tab.expect_journal_details_header(text: user.name)

    wp_page.click_automation("Escalate")
    wp_page.expect_attributes priority: immediate_priority.name,
                              status: default_status.name,
                              assignee: "-",
                              "customField#{list_custom_field.id}" => selected_list_custom_field_options.map(&:name).join("\n")

    activity_tab.expect_journal_mention(text: other_member_user.name)

    wp_page.click_automation("Close")
    wp_page.expect_attributes status: closed_status.name,
                              priority: immediate_priority.name

    wp_page.expect_automation("Reset")
    wp_page.expect_no_automation("Close")

    wp_page.click_automation("Reset")

    wp_page.expect_attributes priority: default_priority.name,
                              status: default_status.name,
                              assignee: user.name
    wp_page.expect_no_attribute "customField#{int_custom_field.id}"

    # edit 'Reset' to now be named 'Reject' which sets the status to 'Rejected'
    login_as(admin)

    index_ca_page.visit!

    edit_ca_page = index_ca_page.edit("Reset")

    retry_block do
      edit_ca_page.set_name "Reject"
      edit_ca_page.remove_action "Priority"
      edit_ca_page.set_action "Assignee", "-"
      edit_ca_page.expect_action "assigned_to", nil

      edit_ca_page.set_action "Status", rejected_status.name
      edit_ca_page.expect_action "status", rejected_status.id

      edit_ca_page.set_condition "Status", default_status.name
      edit_ca_page.expect_selected_option default_status.name
    end

    edit_ca_page.save

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Unassign", "Close", "Escalate", "Reject")

    reset = Automation.find_by(name: "Reject")
    expect(reset.actions.length).to eq(3)
    expect(reset.conditions.length).to eq(1)

    index_ca_page.move_top "Move project"
    index_ca_page.move_bottom "Escalate"
    index_ca_page.move_up "Close"
    index_ca_page.move_down "Unassign"

    # Check the altered button
    login_as(user)

    wp_page.visit!

    wp_page.expect_automation("Unassign")
    wp_page.expect_automation("Close")
    wp_page.expect_automation("Escalate")
    wp_page.expect_automation("Move project")
    wp_page.expect_automation("Reject")
    wp_page.expect_no_automation("Reset")
    wp_page.expect_automation_order("Move project", "Close", "Reject", "Unassign", "Escalate")

    wp_page.click_automation("Reject")
    wp_page.expect_attributes assignee: "-",
                              status: rejected_status.name,
                              priority: default_priority.name

    wp_page.expect_automation("Close")
    wp_page.expect_no_automation("Reject")

    # Delete 'Reject' from list of actions
    login_as(admin)

    index_ca_page.visit!

    index_ca_page.delete("Unassign")

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Close", "Escalate", "Reject")

    login_as(user)

    wp_page.visit!

    wp_page.expect_no_automation("Unassign")
    wp_page.expect_automation("Close")
    wp_page.expect_automation("Escalate")
    wp_page.expect_no_automation("Reject")

    # Move project
    wp_page.click_automation("Move project")

    wp_page.expect_attributes assignee: "-",
                              status: rejected_status.name,
                              type: other_type.name.upcase,
                              "customField#{date_custom_field.id}" => (Time.zone.today + 5.days).strftime("%m/%d/%Y")
    expect(page)
      .to have_text(I18n.t("js.project.click_to_switch_to_project", projectname: other_project.name))

    ## Bump the lockVersion and by that force a conflict.
    work_package.reload.touch

    wp_page.click_automation("Escalate", expect_success: false)

    wp_page.expect_conflict_error_banner
  end

  it "editing a current date custom action (Regression #30949)" do
    # create custom action 'Unassign'
    index_ca_page.visit!

    new_ca_page = index_ca_page.new

    new_ca_page.set_name("Current date")
    new_ca_page.set_button_label("Current date")
    new_ca_page.set_description("Sets the current date")
    new_ca_page.add_action("Date", "Current date")

    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Current date")

    date_action = Automation.last
    expect(date_action.actions.length).to eq(1)
    expect(date_action.conditions.length).to eq(0)

    index_ca_page.edit("Current date")
    expect(page).to have_select("automation_actions_date", selected: "Current date")
  end

  it "editing a status custom action (Regression #61888)" do
    # create custom action 'Unassign'
    index_ca_page.visit!

    new_ca_page = index_ca_page.new

    new_ca_page.set_name("Status")
    new_ca_page.set_button_label("Status")
    new_ca_page.set_description("Sets some status")
    new_ca_page.add_action("Status", "Close")

    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Status")

    date_action = Automation.last
    expect(date_action.actions.length).to eq(1)
    expect(date_action.actions.first.value_objects).to contain_exactly(label: "Closed", value: closed_status.id)

    edit_page = index_ca_page.edit("Status")
    page.within "#automations-form--actions" do
      edit_page.expect_selected_option "Close"
    end
  end

  describe "searching a project by its identifier in the project condition" do
    let(:target_project) { other_project }
    let(:control_project) { project }
    let(:new_ca_page) { index_ca_page.new }

    before do
      index_ca_page.visit!

      new_ca_page.set_name("Identifier search")
    end

    def search_project(query)
      search_autocomplete(page.find("#automations-form--conditions opce-project-autocompleter"),
                          query:,
                          results_selector: "body")
    end

    it_behaves_like "a project picker searchable by identifier"

    it "selects the project found by its identifier" do
      dropdown = search_project(target_project.identifier)
      dropdown.find(".ng-option", text: target_project.name).click

      page.within "#automations-form--conditions" do
        new_ca_page.expect_selected_option target_project.name
      end
    end
  end

  it "disables the custom action button and editing other fields when submitting the custom action" do
    # create custom action 'Unassign'
    index_ca_page.visit!

    new_ca_page = index_ca_page.new
    new_ca_page.set_name("Unassign")
    new_ca_page.set_button_label("Unassign")
    new_ca_page.set_description("Removes the assignee")
    new_ca_page.add_action("Assignee", "-")
    new_ca_page.expect_action("assigned_to", nil)

    new_ca_page.create

    index_ca_page.expect_current_path
    index_ca_page.expect_listed("Unassign")

    unassign = Automation.last
    expect(unassign.actions.length).to eq(1)
    expect(unassign.conditions.length).to eq(0)

    login_as(user)

    wp_page.visit!

    wp_page.ensure_page_loaded
    wait_for_network_idle
    wp_page.expect_automation("Unassign")

    # Stop sending ajax requests in order to test disabled fields upon submit
    wp_page.disable_ajax_requests

    wp_page.click_automation("Unassign", expect_success: false)
    wp_page.expect_automation_disabled("Unassign")
    find('[data-field-name="estimatedTime"]').click
    expect(page).to have_css("#wp-#{work_package.id}-inline-edit--field-estimatedTime[disabled]")
  end

  context "with baseline enabled" do
    let(:wp_table) { Pages::WorkPackagesTable.new(project) }
    let(:query) do
      create(:query,
             name: "Timestamps Query",
             project:,
             user:,
             timestamps: [(work_package.created_at - 1.day).iso8601, "PT0S"])
    end

    before do
      create(:automation, :with_button_trigger,
             actions: [Automations::Actions::AssignedTo.new],
             name: "Unassign")
    end

    it "executes the custom action (Regression#49588)" do
      login_as(user)
      wp_table.visit_query(query)
      wp_table.expect_work_package_listed(work_package)
      wp_page = wp_table.open_full_screen_by_link(work_package)

      wp_page.ensure_page_loaded

      wp_page.click_automation("Unassign", expect_success: true)
    end
  end

  context "with a multi_user field (Bug#64981)" do
    it "saves when a user is assigned to the custom field" do
      index_ca_page.visit!

      new_ca_page = index_ca_page.new
      new_ca_page.set_name("MultiUser")
      new_ca_page.set_button_label("MultiUser")
      new_ca_page.set_description("Multiple User Custom Field Test")
      new_ca_page.add_action(multi_user_custom_field.name, other_member_user.name)
      new_ca_page.expect_action(multi_user_custom_field.name, [other_member_user.name])

      new_ca_page.create

      index_ca_page.expect_current_path
      index_ca_page.expect_listed("MultiUser")

      edit_ca_page = index_ca_page.edit("MultiUser")
      edit_ca_page.expect_action(multi_user_custom_field.name, [other_member_user.name])
    end
  end

  context "when staying on the page for multiple changes (Bug#OP-19472)",
          with_settings: { work_packages_identifier: "semantic" } do
    let!(:unassign_ca) do
      create(:automation, :with_button_trigger,
             actions: [Automations::Actions::AssignedTo.new],
             name: "Unassign")
    end

    let!(:responsible_ca) do
      create(:member,
             principal: admin,
             project: project,
             roles: [role])
      create(:automation, :with_button_trigger,
             actions: [Automations::Actions::Responsible.new(values: ["current_user"])],
             name: "Be responsible")
    end

    before do
      # This is done to fix the id that breaks because the wp is created outside of the
      # semantic identifier scope.
      previous_identifier = project.identifier
      project.update!(identifier: "RENAMED")
      project.handle_semantic_rename(previous_identifier)
      work_package.reload
    end

    it "works when clicking two buttons" do
      wp_page.visit!

      wp_page.click_automation(unassign_ca.name, expect_success: true)

      wp_page.click_automation(responsible_ca.name, expect_success: true)

      wp_page.expect_attributes(
        assignee: "-",
        responsible: admin.name
      )
    end
  end
end
