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

module OpPrimer
  # @logical_path OpenProject/Primer
  class AttributesGroupComponentPreview < Lookbook::Preview
    def default; end

    # @param padding [Symbol] select [default, condensed]
    # @param scheme [Symbol] select [default, muted]
    def playground(padding: :default, scheme: :default)
      render(OpPrimer::AttributesGroupComponent.new(padding: padding.to_sym, scheme: scheme.to_sym)) do |component|
        component.with_attribute(key: "Some key") { "A value" }
        component.with_attribute(key: "A considerably longer key") { "Another value" }
      end
    end

    def with_header; end

    def with_long_values; end

    def condensed
      render(OpPrimer::AttributesGroupComponent.new(padding: :condensed)) do |component|
        component.with_attribute(key: "Some key") { "A value" }
        component.with_attribute(key: "A considerably longer key") { "Another value" }
      end
    end

    def muted
      render(OpPrimer::AttributesGroupComponent.new(scheme: :muted)) do |component|
        component.with_attribute(key: "Some key") { "A value" }
        component.with_attribute(key: "A considerably longer key") { "Another value" }
      end
    end
  end
end
