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

Capybara.add_selector(:rich_text_field, locator_type: [String, Symbol]) do
  label "rich text field (CKEditor)"

  xpath do |locator, **_options|
    xpath = XPath.descendant(:"opce-ckeditor-augmented-textarea")
    next xpath if locator.nil?

    locator = locator.to_s
    attr_matcher = XPath.attr(:"text-area-id") == XPath.anywhere(:label)[XPath.string.n.is(locator)].attr(:for)
    xpath[attr_matcher] + locate_label(locator).descendant(xpath)
  end
end

module Capybara
  module RSpecMatchers
    def have_rich_text_field(locator = nil, **, &)
      Matchers::HaveSelector.new(:rich_text_field, locator, **, &)
    end

    def have_no_rich_text_field(locator = nil, **, &)
      Matchers::NegatedMatcher.new(have_rich_text_field(locator, **, &))
    end
  end
end
