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

RSpec.describe TabsHelper do
  include described_class

  let(:given_tab) do
    { name: "avatar",
      partial: "avatars/users/avatar_tab",
      path: ->(params) { edit_user_path(params[:user], tab: :avatar) },
      label: :label_avatar }
  end

  let(:expected_tab) do
    { name: "avatar",
      partial: "avatars/users/avatar_tab",
      path: "/users/2/edit/avatar",
      label: :label_avatar }
  end

  describe "render_tabs" do
    it "renders a Blankslate when there are no tabs" do
      rendered = helper.render_tabs([])

      expect(rendered).to have_heading(I18n.t(:label_no_data), level: 3)
      expect(rendered).to have_css(".blankslate")
      expect(rendered).to have_no_css("p.nodata")
    end

    it "renders the tab partial when tabs are available" do
      tabs = [{ name: "avatar", label: :label_avatar }]
      form = Object.new
      allow(helper).to receive(:selected_tab).with(tabs).and_return(tabs.first)
      allow(helper).to receive(:render).with(
        partial: "common/tabs",
        locals: { f: form, tabs:, selected_tab: tabs.first },
        formats: [:html]
      ).and_return("Tabs")

      expect(helper.render_tabs(tabs, form)).to eq("Tabs")
    end
  end

  describe "tabs_for_key" do
    let(:current_user) { build(:user) }
    let(:user) { build(:user, id: 2) }

    before do
      allow(OpenProject::Ui::ExtensibleTabs)
        .to receive(:enabled_tabs)
        .with(:user, a_hash_including(user:, current_user:))
        .and_return [given_tab]
    end

    it "returns an evaluated path" do
      tabs = tabs_for_key(:user, user:)
      expect(response).to have_http_status :ok
      expect(tabs).to eq([expected_tab])
    end
  end
end
