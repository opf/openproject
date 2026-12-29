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

require "rails_helper"
require_module_spec_helper

RSpec.describe LlmConnections::DisabledBlankslateComponent, type: :component do
  let(:enable_path) { "/admin/llm_connection?llm_connection%5Bllm_features_enabled%5D=1" }

  subject(:rendered_component) do
    with_request_url "/admin/llm_connection" do
      render_inline(described_class.new)
    end
  end

  it "says that LLMs are disabled and that the previous settings return" do
    rendered_component

    expect(page).to have_test_selector(described_class::TEST_SELECTOR)
    expect(page).to have_css("h2", text: "LLMs are disabled for this instance")
    expect(page).to have_text("Previous connection settings will be restored.")
    expect(page).to have_css("svg.octicon-no-entry")
  end

  it "enables LLMs with a PATCH request from its button" do
    rendered_component

    expect(page).to have_link("Enable LLM", href: enable_path)
    expect(page).to have_css("a[href='#{enable_path}'][data-turbo-method='patch']")
  end

  context "when the environment sets the switch" do
    before do
      allow(Settings::Definition[:llm_features_enabled]).to receive_messages(writable?: false, value: false)
    end

    it "offers no button and says why" do
      rendered_component

      expect(page).to have_no_link("Enable LLM")
      expect(page).to have_text(I18n.t("admin.llm_connections.form.llm_features_enabled_caption_env"))
      expect(page).to have_no_text("Previous connection settings will be restored.")
    end
  end
end
