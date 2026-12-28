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
require_module_spec_helper

RSpec.describe "Text assistant details", :js, :llm_server_helpers, :webmock,
               with_ee: %i[text_assistant],
               with_flag: { llm_connection: true, ai_text_actions: true },
               with_settings: { llm_features_enabled: true } do
  include Components::Autocompleter::NgSelectAutocompleteHelpers

  shared_let(:admin) { create(:admin) }

  let(:base_url) { "https://example.com/v1" }
  let!(:provider) { create(:inference_provider, :with_models, title: "First", base_url:) }

  current_user { admin }

  before { create(:llm_model, inference_provider: provider, external_id: "gpt-5.1") }

  it "saves a model with its thinking effort and says when the temperature is not sent" do
    visit admin_text_actions_path

    select_autocomplete(find_test_selector("llm-feature-binding--provider-description_assistant"),
                        query: "First", select_text: "First")
    select_autocomplete(find_test_selector("llm-feature-binding--model-description_assistant"),
                        query: "gpt-5.1", select_text: "gpt-5.1")
    find_test_selector("llm-feature-binding--submit-description_assistant").click

    expect(page).to have_text(I18n.t("admin.llm_feature_bindings.update.success_text_assistant"))
    expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", selected: "Off")

    select "Low", from: "llm_feature_binding[ai_text_assistant_thinking]"
    find_test_selector("llm-feature-binding--submit-description_assistant").click

    expect(page).to have_text(I18n.t("admin.llm_feature_bindings.form.temperature.muted_by_thinking"))
    expect(page).to have_select("llm_feature_binding[ai_text_assistant_thinking]", selected: "Low")

    RequestStore.clear!
    expect(Setting.ai_text_assistant_thinking).to eq("low")
  end

  it "shows a refused value with its error below the field, without leaving the page" do
    LlmConnection.current.update!(default_chat_model: provider.models.find_by!(external_id: "qwen3.6-27b"))
    stub_request(:post, "#{base_url}/chat/completions")
      .to_return(status: 400, headers: { "Content-Type" => "application/json" },
                 body: { error: { message: "Unsupported value: 'reasoning_effort'" } }.to_json)

    visit admin_text_actions_path

    fill_in "llm_feature_binding[ai_text_assistant_thinking]", with: "bogus"
    find_test_selector("llm-feature-binding--submit-description_assistant").click

    expect(page).to have_text(I18n.t(:ai_text_assistant_thinking_rejected,
                                     scope: "activerecord.errors.models.setting.attributes.base"))
    expect(page).to have_current_path(admin_text_actions_path)
    expect(page).to have_field("llm_feature_binding[ai_text_assistant_thinking]", with: "bogus")
  end
end
