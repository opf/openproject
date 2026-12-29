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

RSpec.describe HealthReports::TallyMessageComponent, type: :component do
  before { render_inline(described_class.new(tally)) }

  context "with failures" do
    let(:tally) { { success: 2, warning: 1, failure: 2 } }

    it "reports the failures as critical" do
      expect(page).to have_css(".InlineMessage[data-variant='critical']", text: "2 checks failed")
    end
  end

  context "with warnings but no failures" do
    let(:tally) { { success: 2, warning: 1 } }

    it "reports the warnings" do
      expect(page).to have_css(".InlineMessage[data-variant='warning']", text: "1 check returned a warning")
    end
  end

  context "with successes and skipped checks only" do
    let(:tally) { { success: 2, skipped: 1 } }

    it "reports success" do
      expect(page).to have_css(".InlineMessage[data-variant='success']", text: "All checks passed")
    end
  end
end
