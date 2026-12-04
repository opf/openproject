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

RSpec.describe "User custom field section fields move dialog", type: :rails_request do
  shared_let(:section_a) { create(:user_custom_field_section, name: "Section A", attribute_order: %w[login]) }
  shared_let(:section_b) { create(:user_custom_field_section, name: "Section B") }
  shared_let(:section_c) { create(:user_custom_field_section, name: "Section C") }
  shared_let(:cf) { create(:user_custom_field, user_custom_field_section: section_a) }

  def dialog = Capybara.string(Nokogiri::HTML5.fragment(response.body).css("template").inner_html)

  def get_dialog(key)
    get move_dialog_admin_settings_user_custom_field_section_field_path(key),
        headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  context "as admin" do
    current_user { create(:admin) }

    shared_examples "a move dialog" do
      it "names the field and its section, offering every other section to the drop endpoint" do
        get_dialog(key)

        expect(response).to have_http_status(:ok)

        expect(dialog).to have_css("[data-test-selector='move-to-section-description']",
                                   exact_text: "Move #{label} from Section A to another section.")

        form = dialog.find("form[action='#{drop_admin_settings_user_custom_field_section_field_path(key)}']")

        expect(form.all("select[name='list_id'] option").map(&:text)).to eq(["Section B", "Section C"])
        expect(form).to have_field("list_type", type: :hidden, with: "user_field")
        expect(form).to have_field("prev_id", type: :hidden, with: "")
      end
    end

    context "for a custom field" do
      let(:key) { cf.id.to_s }
      let(:label) { cf.name }

      it_behaves_like "a move dialog"
    end

    context "for a built-in attribute" do
      let(:key) { "login" }
      let(:label) { User.human_attribute_name(:login) }

      it_behaves_like "a move dialog"
    end

    context "for a key that names no field" do
      it "responds not found with a flash and redraws the sections" do
        get_dialog("0")

        expect(response).to have_http_status(:not_found)
        expect(dialog).to have_css(".Banner-title", text: I18n.t(:notice_file_not_found))
        expect(response.body).to have_css(
          'turbo-stream[action="replace"][method="morph"]' \
          '[target="settings-user-custom-field-sections-index-component"]'
        )
      end
    end

    context "for a built-in attribute no section lists" do
      it "responds not found" do
        get_dialog("mail")

        expect(response).to have_http_status(:not_found)
      end
    end
  end

  context "as a non-admin" do
    current_user { create(:user) }

    it "is forbidden" do
      get_dialog(cf.id.to_s)

      expect(response).to have_http_status(:forbidden)
    end
  end
end
