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

RSpec.describe WorkPackages::Admin::Settings::CategoriesSectionComponent, type: :component do
  subject(:component) { described_class.new(state:) }

  context "when planned" do
    let(:state) { :planned }

    it "announces the upcoming choice without offering a switch" do
      render_inline(component)

      expect(page).to have_text("You will be able to choose to enable multiple values before this automatic conversion happens.")
      expect(page).to have_no_link("Enable multiple values")
    end
  end

  context "when action is required" do
    let(:state) { :action_required }

    context "and the setting is writable" do
      before do
        allow(Settings::Definition[:work_package_multiple_categories]).to receive(:writable?).and_return(true)
      end

      it "offers the switch" do
        render_inline(component)

        expect(page).to have_link("Enable multiple values")
        expect(page).to have_text("Action required")
        expect(page).to have_no_text("You will be able to choose")
      end
    end

    context "and the setting is not writable" do
      before do
        allow(Settings::Definition[:work_package_multiple_categories]).to receive(:writable?).and_return(false)
      end

      it "explains the environment configuration instead of offering the switch" do
        render_inline(component)

        expect(page).to have_no_link("Enable multiple values")
        expect(page).to have_text("These settings are configured via environment variables.")
      end
    end
  end

  context "when completed" do
    let(:state) { :completed }

    it "lists the recent changes with the documentation link" do
      render_inline(component)

      expect(page).to have_text("The “Categories” field now allows multiple values.")
      expect(page).to have_link(
        "our documentation",
        href: OpenProject::Static::Links.url_for(:multiple_categories_documentation)
      )
    end
  end

  context "with an unknown state" do
    let(:state) { :bogus }

    it "raises" do
      expect { component }.to raise_error(ArgumentError, /Unknown state/)
    end
  end
end
