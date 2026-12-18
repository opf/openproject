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

module AI
  module SubjectSuggestions
    class PlainSubject
      MAX_LENGTH = 255
      QUOTES = {
        '"' => '"', "'" => "'", "`" => "`", "“" => "”", "„" => "“", "‘" => "’", "‚" => "‘",
        "«" => "»", "»" => "«", "‹" => "›", "「" => "」"
      }.freeze

      def self.call(text) = new(text).call

      def initialize(text)
        @text = text.to_s
      end

      def call
        unquote(first_block).truncate(MAX_LENGTH, separator: " ", omission: "")
      end

      private

      def first_block
        blocks = Nokogiri::HTML5.fragment(Commonmarker.to_html(@text)).children
        blocks.select { it.element? || it.text? }.map { it.text.squish }.find(&:present?).to_s
      end

      def unquote(line)
        while line.length > 1 && (closing = QUOTES[line[0]]) && line.end_with?(closing)
          line = line[1...-1].strip
        end
        line
      end
    end
  end
end
