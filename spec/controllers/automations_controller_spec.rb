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

RSpec.describe AutomationsController, with_ee: %i[custom_actions] do
  let(:admin) { build(:admin) }
  let(:non_admin) { build(:user) }
  let(:action) { build_stubbed(:automation) }
  let(:params) do
    { automation: { name: "blubs",
                    actions: { assigned_to: 1 } } }
  end

  shared_examples_for "requires enterprise token" do
    context "without an enterprise token", with_ee: false do
      before do
        login_as(admin)

        call
      end

      it "redirects to index" do
        expect(response).to redirect_to action: :index
      end
    end
  end

  shared_examples_for "403 for non admins" do
    context "for non admins" do
      before do
        login_as(non_admin)

        call
      end

      it "returns 403" do
        expect(response.response_code)
          .to be 403
      end
    end
  end

  describe "#index" do
    let(:call) { get :index }
    let!(:automation) { create(:automation, :with_button_trigger) }

    context "for admins" do
      before do
        login_as(admin)

        call
      end

      it "returns 200" do
        expect(response.response_code)
          .to be 200
      end

      it "renders index template" do
        expect(response)
          .to render_template("index")
      end

      it "assigns the automations" do
        expect(assigns(:automations))
          .to contain_exactly(automation)
      end
    end

    context "without an enterprise token", with_ee: false do
      before do
        login_as(admin)

        call
      end

      it "renders ok" do
        expect(response.response_code).to be 200
      end
    end

    it_behaves_like "403 for non admins"
  end

  describe "#new" do
    let(:call) { get(:new) }

    context "for admins" do
      before do
        login_as(admin)

        allow(Automation)
          .to receive(:new)
          .and_return(action)

        call
      end

      it "returns 200" do
        expect(response.response_code)
          .to be 200
      end

      it "renders new template" do
        expect(response)
          .to render_template("new")
      end

      it "assigns automation" do
        expect(assigns(:automation))
          .to eql action
      end
    end

    it_behaves_like "403 for non admins"
    it_behaves_like "requires enterprise token"
  end

  describe "#create" do
    let(:call) { post :create, params: }
    let(:current_user) { admin }
    let(:service_success) { true }
    let(:permitted_params) do
      ActionController::Parameters
        .new(params)
        .require(:automation)
        .permit(:name)
        .merge(ActionController::Parameters.new(actions: { assigned_to: "1" }).permit!)
    end
    let!(:service) do
      service = instance_double(Automations::CreateService)

      allow(Automations::CreateService)
        .to receive(:new)
        .with(user: admin)
        .and_return(service)

      allow(service)
        .to receive(:call)
        .with(attributes: permitted_params.to_h.merge(conditions: {}))
        .and_yield(service_result)

      service
    end
    let(:service_result) do
      ServiceResult.new(success: service_success,
                        result: action)
    end

    context "for admins" do
      before do
        login_as(current_user)

        call
      end

      context "on success" do
        it "redirects to index" do
          expect(response)
            .to redirect_to(automations_path)
        end
      end

      context "on failure" do
        let(:service_success) { false }

        it "renders new" do
          expect(response)
            .to render_template(:new)
        end

        it "assigns custom action" do
          expect(assigns[:automation])
            .to eql action
        end
      end
    end

    it_behaves_like "403 for non admins"
    it_behaves_like "requires enterprise token"
  end

  describe "#edit" do
    let(:params) do
      { id: "42" }
    end
    let(:call) do
      get :edit, params:
    end

    before do
      allow(Automation)
        .to receive(:find)
        .with(params[:id])
        .and_return(action)
    end

    context "for admins" do
      before do
        login_as(admin)

        call
      end

      it "returns 200" do
        expect(response.response_code)
          .to be 200
      end

      it "renders edit template" do
        expect(response)
          .to render_template("edit")
      end

      it "assigns automation" do
        expect(assigns(:automation))
          .to eql action
      end
    end

    context "for admins on invalid id" do
      before do
        allow(Automation)
          .to receive(:find)
          .with(params[:id])
          .and_raise(ActiveRecord::RecordNotFound)

        login_as(admin)

        call
      end

      it "returns 404 NOT FOUND" do
        expect(response.response_code)
          .to be 404
      end
    end

    it_behaves_like "403 for non admins"
    it_behaves_like "requires enterprise token"
  end

  describe "#update" do
    let(:call) { patch :update, params: }
    let(:current_user) { admin }
    let(:service_success) { true }
    let(:permitted_params) do
      ActionController::Parameters
        .new(params)
        .require(:automation)
        .permit(:name)
        .merge(ActionController::Parameters.new(actions: { assigned_to: "1" }).permit!)
    end
    let(:params) do
      { automation: { name: "blubs",
                      actions: { assigned_to: 1 } },
        id: "42" }
    end
    let!(:service) do
      service = instance_double(Automations::UpdateService)

      allow(Automations::UpdateService)
        .to receive(:new)
        .with(user: admin, automation: action)
        .and_return(service)

      allow(service)
        .to receive(:call)
        .with(attributes: permitted_params.to_h.merge(conditions: {}))
        .and_yield(service_result)

      service
    end
    let(:service_result) do
      ServiceResult.new(success: service_success,
                        result: action)
    end

    before do
      allow(Automation)
        .to receive(:find)
        .with(params[:id])
        .and_return(action)
    end

    context "for admins" do
      before do
        login_as(current_user)

        call
      end

      context "on success" do
        it "redirects to index" do
          expect(response)
            .to redirect_to(automations_path)
        end
      end

      context "on failure" do
        let(:service_success) { false }

        it "rerenders edit action" do
          expect(response)
            .to render_template(:edit)
        end

        it "assigns the action" do
          expect(assigns[:automation])
            .to eql(action)
        end
      end
    end

    context "for admins on invalid id" do
      before do
        allow(Automation)
          .to receive(:find)
          .with(params[:id])
          .and_raise(ActiveRecord::RecordNotFound)

        login_as(current_user)

        call
      end

      it "returns 404 NOT FOUND" do
        expect(response.response_code)
          .to be 404
      end
    end

    it_behaves_like "403 for non admins"
    it_behaves_like "requires enterprise token"
  end

  describe "#destroy" do
    let(:call) { delete :destroy, params: }
    let(:current_user) { admin }
    let(:params) do
      { id: "42" }
    end

    before do
      allow(Automation)
        .to receive(:find)
        .with(params[:id])
        .and_return(action)
    end

    context "for admins" do
      before do
        allow(action)
          .to receive(:destroy!)
          .and_return(true)

        login_as(current_user)

        call
      end

      it "destroys the automation" do
        expect(action)
          .to have_received(:destroy!)
      end

      it "redirects to index" do
        expect(response)
          .to redirect_to(automations_path)
      end
    end

    context "for admins on invalid id" do
      before do
        allow(Automation)
          .to receive(:find)
          .with(params[:id])
          .and_raise(ActiveRecord::RecordNotFound)

        login_as(current_user)

        call
      end

      it "returns 404 NOT FOUND" do
        expect(response.response_code)
          .to be 404
      end
    end

    context "for admins without an enterprise token", with_ee: false do
      before do
        allow(action)
          .to receive(:destroy!)
          .and_return(true)

        login_as(admin)

        call
      end

      it "redirects to index" do
        expect(response).to redirect_to action: :index
        expect(action).to have_received(:destroy!)
      end
    end

    it_behaves_like "403 for non admins"
  end

  describe "the trigger field" do
    render_views

    let(:automation) { create(:automation, :with_button_trigger) }
    let(:button_type) { Automations::Triggers::Button.name }
    let(:received_type) { Automations::Triggers::StatusReportReceived.name }
    let(:updated_type) { Automations::Triggers::StatusReportUpdated.name }
    let(:trigger_type_select) { "select[name='automation[triggers_attributes][0][type]']" }
    let(:button_fields) { "fieldset[data-value='#{button_type}']" }

    before do
      login_as(admin)
    end

    shared_examples_for "a trigger select" do
      it "offers every registered trigger type" do
        options = response.parsed_body.css("#{trigger_type_select} option")

        expect(options.pluck(:value)).to eq([button_type, received_type, updated_type])
      end

      it "requires a label for a button trigger", :aggregate_failures do
        fields = response.parsed_body.at_css(button_fields)

        expect(fields).not_to have_attribute("hidden")
        expect(fields).not_to have_attribute("disabled")
        expect(fields.at_css("input[required]")).to be_present
      end
    end

    context "on a new automation" do
      before { get(:new) }

      it_behaves_like "a trigger select"
    end

    context "on an existing automation" do
      before { get(:edit, params: { id: automation.id }) }

      it_behaves_like "a trigger select"

      it "preselects the stored trigger type" do
        selected = response.parsed_body.at_css("#{trigger_type_select} option[selected]")

        expect(selected[:value]).to eq(button_type)
      end
    end

    context "on an import automation" do
      let(:priority) { create(:priority) }
      let(:automation) do
        build(:automation).tap do |import_automation|
          import_automation.triggers.build(type: updated_type)
          import_automation.save!
        end
      end

      it "shows the stored trigger selection and disables the button label", :aggregate_failures do
        get :edit, params: { id: automation.id }

        selected = response.parsed_body.at_css("#{trigger_type_select} option[selected]")
        fields = response.parsed_body.at_css(button_fields)

        expect(selected[:value]).to eq(updated_type)
        expect(fields).to have_attribute("hidden")
        expect(fields).to have_attribute("disabled")
      end

      it "requires a label when switching to a button trigger", :aggregate_failures do
        original_trigger = automation.triggers.sole
        trigger_params = { id: original_trigger.id, type: button_type, options: { button_label: "" } }

        patch :update, params: {
          id: automation.id,
          automation: { name: automation.name, actions: { priority: priority.id }, triggers_attributes: [trigger_params] }
        }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.at_css("#{trigger_type_select} option[selected]")[:value]).to eq(button_type)
        expect(response.parsed_body.at_css("#{button_fields} input[required]")[:value]).to eq("")
        expect(automation.reload.triggers.sole).to eq(original_trigger)
      end
    end

    context "when saving a trigger" do
      let(:priority) { create(:priority) }
      let(:actions) { { priority: priority.id } }

      it "creates an import automation without a button label" do
        post :create, params: {
          automation: { name: "Report received", actions:, triggers_attributes: { "0" => { type: received_type } } }
        }

        expect(response).to redirect_to(automations_path)
        expect(Automation.find_by!(name: "Report received").triggers.sole).to be_a(Automations::Triggers::StatusReportReceived)
      end

      it "retains the selected type and stored trigger ID when a change fails validation", :aggregate_failures do
        original_trigger = automation.triggers.sole
        trigger_params = { "0" => { id: original_trigger.id, type: updated_type } }

        patch :update, params: {
          id: automation.id,
          automation: { name: "x" * 256, actions:, triggers_attributes: trigger_params }
        }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.parsed_body.at_css("#{trigger_type_select} option[selected]")[:value]).to eq(updated_type)
        expect(response.parsed_body.at_css("input[name='automation[triggers_attributes][0][id]']")[:value])
          .to eq(original_trigger.id.to_s)
        expect(automation.reload.triggers.sole).to eq(original_trigger)

        patch :update, params: {
          id: automation.id,
          automation: { name: "Report updated", actions:, triggers_attributes: trigger_params }
        }

        expect(response).to redirect_to(automations_path)
        expect(automation.reload.triggers.sole).to be_a(Automations::Triggers::StatusReportUpdated)
        expect(Automations::Triggers::Base.exists?(original_trigger.id)).to be false
      end

      it "rejects an unregistered trigger class", :aggregate_failures do
        expect do
          post :create, params: {
            automation: { name: "Invalid trigger", actions:, triggers_attributes: { "0" => { type: "User" } } }
          }
        end.not_to change(Automation, :count)

        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end
end
