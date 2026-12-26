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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Planner
  module BuiltIn
    # Refuses to save or delete the records behind to-dos. Including models name the attribute that tells
    # them apart, and the BuiltIn method returning its value.
    module Locked
      extend ActiveSupport::Concern

      included do
        class_attribute :built_in_attribute, :built_in_reader, instance_accessor: false

        before_save :keep_built_in_unchanged, prepend: true
        before_destroy :keep_built_in_unchanged, prepend: true
      end

      class_methods do
        def locked_by(attribute, reader)
          self.built_in_attribute = attribute
          self.built_in_reader = reader
        end

        def without_built_in(relation)
          id = BuiltIn.public_send(built_in_reader)
          id ? relation.where.not(built_in_attribute => id) : relation
        end
      end

      private

      def keep_built_in_unchanged
        return if BuiltIn.unlocked?

        id = BuiltIn.public_send(self.class.built_in_reader)
        attribute = self.class.built_in_attribute
        return if id.nil? || [self[attribute], attribute_in_database(attribute)].exclude?(id)

        errors.add(:base, I18n.t("planner.errors.built_in"))
        throw :abort
      end
    end
  end
end
