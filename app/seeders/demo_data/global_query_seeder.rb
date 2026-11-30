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

module DemoData
  class GlobalQuerySeeder < Seeder
    self.attribute_names_for_required_references = %w[type version assigned_to]

    def seed_data!
      print_status "    ↳ Creating global queries" do
        seed_global_queries
      end
    end

    def applicable?
      Query.global.none? && super
    end

    # On existing installations, the types are only looked up by their name. If they were
    # renamed or deleted, the references are missing and the queries cannot be built.
    def all_required_references
      get_required_references(seed_data.lookup("global_queries"))
    end

    private

    def seed_global_queries
      seed_data.each("global_queries") do |config|
        DemoData::QueryBuilder.new(config, project: nil, user: admin_user, seed_data:).create!
      end
    end
  end
end
