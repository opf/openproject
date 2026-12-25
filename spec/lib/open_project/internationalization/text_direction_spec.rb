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

RSpec.describe OpenProject::Internationalization::TextDirection do
  describe ".for" do
    it "is right-to-left for Persian, Arabic, Hebrew and Central Kurdish" do
      expect(%i[fa ar he ckb-IR].map { |locale| described_class.for(locale) }).to all(eq("rtl"))
    end

    it "is left-to-right for other languages" do
      expect(%i[en de zh-CN fr].map { |locale| described_class.for(locale) }).to all(eq("ltr"))
    end

    it "defaults to the current locale" do
      I18n.with_locale(:fa) { expect(described_class.for).to eq("rtl") }
      I18n.with_locale(:en) { expect(described_class.for).to eq("ltr") }
    end
  end
end
