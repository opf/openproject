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

RSpec.describe "Search mode preference", :skip_csrf,
               type: :rails_request,
               with_ee: %i[semantic_search],
               with_flag: { llm_connection: true, semantic_search: true },
               with_settings: { llm_features_enabled: true } do
  let(:user) { create(:user) }
  let(:semantic_index) { create(:semantic_index, :ready) }

  before do
    create(:inference_provider, :with_models)
    create(:llm_feature_binding,
           llm_connection: LlmConnection.current,
           feature_key: "semantic_search",
           semantic_index:)
    login_as user
  end

  it "is offered on the interface page" do
    get "/my/interface"

    expect(page).to have_select("pref[search_mode]", selected: "Hybrid", options: %w[Hybrid Keyword])
  end

  it "is stored" do
    patch "/my/settings", params: { pref: { search_mode: "keyword" } }

    expect(user.pref.reload.search_mode).to eq "keyword"
  end

  context "with the feature flag off", with_flag: { semantic_search: false } do
    it "is not offered on the interface page" do
      get "/my/interface"

      expect(page).to have_no_field("pref[search_mode]")
    end
  end

  context "without an enterprise token", with_ee: false do
    it "is not offered on the interface page" do
      get "/my/interface"

      expect(page).to have_no_field("pref[search_mode]")
    end
  end
end
