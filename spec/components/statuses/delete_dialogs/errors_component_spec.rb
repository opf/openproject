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

RSpec.describe Statuses::DeleteDialogs::ErrorsComponent, type: :component do
  let(:status) { create(:status, name: "In review") }

  before do
    contract = Statuses::DeleteContract.new(status, build_stubbed(:admin)).tap(&:validate)
    render_inline(described_class.new(status, errors: contract.errors))
  end

  def filters_of(link)
    query = Rack::Utils.parse_query(URI.parse(link[:href]).query)
    JSON.parse(query["query_props"] || query["filters"])
  end

  context "for the global default status" do
    let(:status) { create(:default_status, name: "New") }

    it "asks to make another status the default first" do
      expect(page).to have_css("h2", text: "“New” cannot be deleted")
      expect(page).to have_text("It is the default status. Make another status the default first.")
      expect(page).to have_no_link
    end
  end

  context "for the global default status that workflows and work packages, some archived, still use" do
    let(:status) do
      create(:default_status, name: "New").tap do |default|
        create(:named_workflow, default_status: default)
        create_list(:work_package, 2, status: default)
        create(:work_package, status: default, project: create(:project, active: false))
      end
    end

    # The work packages' types bring workflows of their own defaulting to the global default.
    it "gives every reason in one description, the defaults first" do
      first = Regexp.escape("It is the default status. Make another status the default first.")
      last = Regexp.escape("3 work packages still use it. 1 archived project has to be reactivated.")

      expect(page)
        .to have_css("p", text: /\A#{first} \d+ workflows use it as their default status\. #{last}\z/, normalize_ws: true)
    end

    it "shows the workflows, the work packages and the archived projects, in the order of the reasons" do
      expect(page.all(:link).map { it.text.strip }).to eq(["Show workflows", "Show work packages", "Show archived projects"])
    end
  end

  context "when work packages use it" do
    let(:status) { create(:status, name: "In review").tap { create_list(:work_package, 2, status: it) } }

    it "counts them" do
      expect(page).to have_css("h2", text: "“In review” cannot be deleted")
      expect(page).to have_text("2 work packages still use it.")
    end

    it "shows them in a new tab" do
      link = page.find_link("Show work packages")

      expect(link[:target]).to eq("_blank")
      expect(filters_of(link)["f"]).to contain_exactly({ "n" => "status", "o" => "=", "v" => [status.id.to_s] })
    end

    it "offers no workflows to show" do
      expect(page).to have_no_link("Show workflows")
    end
  end

  context "when work packages use it in archived projects" do
    let(:archived_projects) { create_list(:project, 2, active: false) }
    let(:status) do
      create(:status).tap do |status|
        archived_projects.each { |project| create(:work_package, status:, project:) }
      end
    end

    it "asks to reactivate those projects first" do
      expect(page).to have_text("2 archived projects have to be reactivated.")
    end

    it "shows them in a new tab" do
      link = page.find_link("Show archived projects")

      expect(link[:target]).to eq("_blank")
      expect(filters_of(link))
        .to match([{ "active" => { "operator" => "=", "values" => ["f"] } },
                   { "id" => { "operator" => "=", "values" => match_array(archived_projects.map { it.id.to_s }) } }])
    end
  end

  context "when work packages use it in active projects only" do
    let(:status) { create(:status).tap { create(:work_package, status: it) } }

    it "offers no archived projects to show" do
      expect(page).to have_no_link("Show archived projects")
    end
  end

  context "when workflows use it as their default" do
    let(:status) { create(:status).tap { create(:named_workflow, default_status: it) } }

    it "counts them" do
      expect(page).to have_text("1 workflow uses it as its default status.")
    end

    it "shows them in a new tab" do
      link = page.find_link("Show workflows")

      expect(link[:target]).to eq("_blank")
      expect(filters_of(link)).to eq([{ "default_status_id" => { "operator" => "=", "values" => [status.id] } }])
    end

    it "offers no work packages to show" do
      expect(page).to have_no_link("Show work packages")
    end
  end
end
