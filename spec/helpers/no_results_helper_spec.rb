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

RSpec.describe NoResultsHelper do
  before do
    allow(helper).to receive(:t).with(".no_results_title_text", cascade: true).and_return("Nothing here!")
    allow(helper).to receive(:t).with(".no_results_content_text").and_return("Add some foo")
  end

  describe "#no_results_box" do
    it "renders the title as a level 3 heading by default" do
      no_results_box = helper.no_results_box

      expect(no_results_box).to have_heading "Nothing here!", level: 3
      expect(no_results_box).to have_css ".blankslate"
      expect(no_results_box).to have_no_link "Add some foo"
      expect(no_results_box).to have_no_css "p"
    end

    it "supports a level 4 heading inside a section" do
      expect(helper.no_results_box(title_tag: :h4)).to have_heading "Nothing here!", level: 4
    end

    it "hides the decorative icon from assistive technology" do
      expect(helper.no_results_box).to have_css 'svg.octicon-info[aria-hidden="true"]'
    end

    it "renders the action as a regular link" do
      no_results_box = helper.no_results_box(action_url: root_path,
                                             display_action: true)

      expect(no_results_box).to have_text "Nothing here!"
      expect(no_results_box).to have_link "Add some foo", href: "/"
      expect(no_results_box).to have_css "a.Link", text: "Add some foo"
      expect(no_results_box).to have_css "h3 + p.blankslate-description" do |action|
        expect(action).to have_link "Add some foo", href: "/"
      end
    end

    it "omits the action when display_action is false even with a URL" do
      no_results_box = helper.no_results_box(action_url: root_path, display_action: false)

      expect(no_results_box).to have_no_link "Add some foo"
      expect(no_results_box).to have_no_css "p"
    end

    it "omits the action without a URL" do
      no_results_box = helper.no_results_box(display_action: true)

      expect(no_results_box).to have_no_link "Add some foo"
      expect(no_results_box).to have_no_css "p"
    end

    it "supports Rails URL options for the action" do
      no_results_box = helper.no_results_box(action_url: { controller: "/projects", action: "index" },
                                             display_action: true)

      expect(no_results_box).to have_link "Add some foo", href: projects_path
    end

    it "omits the action without action text" do
      no_results_box = helper.no_results_box(action_url: root_path,
                                             display_action: true,
                                             custom_action_text: "")

      expect(no_results_box).to have_no_css "p"
    end

    it "contains title and content_link with custom text" do
      no_results_box = helper.no_results_box(action_url: root_path,
                                             display_action: true,
                                             custom_title: "This is a different title about foo",
                                             custom_action_text: "Link to nowhere")

      expect(no_results_box).to have_heading "This is a different title about foo", level: 3
      expect(no_results_box).to have_link "Link to nowhere", href: "/"
    end
  end
end
