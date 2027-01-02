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

RSpec.describe "Menu links under a relative URL root",
               type: :rails_request,
               with_config: { rails_relative_url_root: "/op" } do
  before { login_as create(:admin) }

  it "prefixes sidebar links" do
    get "/my/account", env: { "SCRIPT_NAME" => "/op" }

    expect(page.find_by_id("main-menu")).to have_link("Account", href: "/op/my/account")
  end

  it "prefixes modules menu links" do
    get "/my/account", env: { "SCRIPT_NAME" => "/op" }

    modules_menu = page.find_by_id("op-app-header--modules-menu-list", visible: :all)
    expect(modules_menu).to have_link("Projects", href: "/op/projects", visible: :all)
  end
end
