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

RSpec.describe "Forms index", :skip_csrf, type: :rails_request do
  shared_let(:admin) { create(:admin) }

  shared_let(:bug) { create(:type, name: "Bug") }
  shared_let(:on_bug) { create(:project, name: "OnBug", types: [bug]) }

  shared_let(:standard_form) { bug.default_variant.form_configuration }

  before_all do
    standard_form.update!(name: "Standard form")
  end

  before { login_as admin }

  it "replaces the filtered results on a stale Turbo page", with_settings: { per_page_options: "1" } do
    get form_configurations_path(page: 9, filters: 'name ~ "Standard"'), as: :turbo_stream

    expect(response).to have_http_status(:ok)
    fragment = Nokogiri::HTML.fragment(response.body)
    results = fragment.at_css('turbo-stream[action="update"]')
    expect(results.text).to include("Standard form", "(1 - 1/1)")
    expect(results.css(".Box-row").size).to eq(1)
  end

  describe "filtering" do
    it "keeps only forms active in no project when the project filter is empty" do
      spare = create(:type, name: "Spare type")
      spare.default_variant.form_configuration.update!(name: "Spare form")

      get form_configurations_path(filters: %(project_id !*))

      expect(page).to have_text("Spare form")
      expect(page).to have_no_text("Standard form")
    end

    it "keeps only forms active in some project when the project filter is not empty" do
      spare = create(:type, name: "Spare type")
      spare.default_variant.form_configuration.update!(name: "Spare form")

      get form_configurations_path(filters: %(project_id *))

      expect(page).to have_text("Standard form")
      expect(page).to have_no_text("Spare form")
    end
  end
end
