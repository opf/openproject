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

RSpec.describe ProjectEnablement::Definition do
  let(:definition) { ProjectEnablementSpecs::TestDefinition.new(subject: [], user: build_stubbed(:admin)) }

  describe "#t" do
    it "falls back to the shared translation, naming the subject" do
      expect(definition.t("bulk_remove.title", count: 2)).to eq("Remove 'Widget' from these projects?")
    end

    it "prefers the page's own translation", :aggregate_failures do
      I18n.backend.store_translations(:en, project_enablement_specs: { bulk_remove: { submit: "Detach" } })

      expect(definition.t("bulk_remove.submit")).to eq("Detach")
      expect(definition.t("disable_all")).to eq("Disable for all projects")
    ensure
      I18n.backend.reload!
    end
  end

  it "builds its paths from the page's route parameters" do
    cost_type_like = Class.new(described_class) do
      def route_params = { controller: "/projects" }
    end

    expect(cost_type_like.new(subject: nil, user: nil).path(:index)).to eq("/projects")
  end
end
