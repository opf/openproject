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

RSpec.describe LlmConnections::DisableDialogComponent, type: :component do
  subject(:rendered_component) do
    with_request_url "/admin/llm_connection" do
      render_inline(described_class.new)
    end
  end

  it "asks whether to disable LLMs and says what is kept" do
    rendered_component

    expect(page).to have_css("dialog##{described_class::DIALOG_ID}")
    expect(page).to have_css("h2", text: "Disable LLMs for this instance?")
    expect(page).to have_text("All LLM-backed AI features stop working.")
    expect(page).to have_text("are kept and return once LLMs are enabled again")
  end

  it "switches the features off when confirmed" do
    rendered_component

    form = page.find("form[action='/admin/llm_connection?llm_connection%5Bllm_features_enabled%5D=0']")
    expect(form).to have_field("_method", type: :hidden, with: "patch")
    expect(form).to have_button("Disable LLMs", type: "submit")
    expect(form).to have_button("Cancel")
  end

  it "asks for no extra confirmation, since nothing is deleted" do
    rendered_component

    expect(page).to have_no_field(type: "checkbox")
  end
end
