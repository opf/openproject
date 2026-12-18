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

RSpec.describe McpTools do
  it "registers every tool once" do
    duplicated = described_class.all.map(&:name).tally.filter_map { |name, count| name if count > 1 }

    expect(duplicated).to be_empty, "registered more than once: #{duplicated.inspect}"
  end

  it "leaves every tool selectable in the admin configuration" do
    McpConfigurationSeeder.new(nil).seed!

    missing = described_class.all.filter_map do |tool|
      tool.qualified_name if McpConfiguration.find_by(identifier: tool.qualified_name).nil?
    end

    expect(missing).to be_empty,
                       "tools without a McpConfiguration row are never advertised: #{missing.inspect}"
  end
end
