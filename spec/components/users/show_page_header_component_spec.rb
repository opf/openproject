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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "rails_helper"

RSpec.describe Users::ShowPageHeaderComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:current_user) { create(:admin) }
  let(:user) { create(:user) }

  before { render_inline(described_class.new(user:, current_user:)) }

  it "links to the edit page for a manageable user" do
    expect(page).to have_link(href: edit_user_path(user))
  end

  context "when viewing a built-in account" do
    let(:user) { User.system }

    it "omits the edit link even for an administrator" do
      expect(page).to have_no_link(href: edit_user_path(user))
    end
  end

  context "when viewing one's own profile without user management permission" do
    let(:current_user) { user }

    it "omits the administrative edit link" do
      expect(page).to have_no_link(href: edit_user_path(user))
    end
  end
end
