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

RSpec.describe Statuses::DeleteDialogs::ConfirmComponent, type: :component do
  let(:status) { create(:status, name: "Developed") }

  before { render_inline(described_class.new(status)) }

  it "asks to confirm the permanent deletion" do
    expect(page).to have_css("h2", text: "Permanently delete “Developed”?")
    expect(page).to have_text("This cannot be undone.")
    expect(page).to have_button("Delete permanently")
  end

  it "deletes the status on confirmation" do
    form = page.find("form[action='/statuses/#{status.id}']")

    expect(form).to have_field("_method", with: "delete", type: :hidden)
  end

  it "mentions no workflow when none uses it" do
    expect(page).to have_no_text("It will be removed")
  end

  context "when workflow transitions use it" do
    let(:status) { create(:status, name: "Developed").tap { create_list(:status_transition, 2, old_status: it) } }

    it "warns that the workflows lose it" do
      expect(page).to have_css("p", text: "It will be removed from 2 workflows. This cannot be undone.",
                                    exact_text: true, normalize_ws: true)
    end
  end
end
