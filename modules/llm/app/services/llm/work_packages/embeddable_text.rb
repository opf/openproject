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

module Llm
  module WorkPackages
    module EmbeddableText
      SANITIZER = Rails::Html::FullSanitizer.new

      DEFAULT_CONTEXT_WINDOW = 8000

      # The newline (chr(10)) keeps subject "ab" with description "c" apart from subject
      # "a" with description "bc".
      DIGEST_SQL = "md5(coalesce(work_packages.subject, '') || chr(10) || coalesce(work_packages.description, ''))"

      # We require a minimum length because embeddings of short or empty texts
      # are close to single word queries and therefore lead to unrelated
      # work packages in the search results
      MIN_SEARCHABLE_BYTES = 10

      # Bytes instead of characters: octet_length is cheap as it reads the size from the value's header
      SEARCHABLE_SQL = "octet_length(coalesce(work_packages.subject, '')) + " \
                       "octet_length(coalesce(work_packages.description, '')) >= #{MIN_SEARCHABLE_BYTES}".freeze

      def self.with_digest(work_packages)
        work_packages.select("work_packages.*", "#{DIGEST_SQL} AS embedded_text_digest")
      end

      def self.for(work_package, context_window: DEFAULT_CONTEXT_WINDOW)
        context_window = context_window.to_i
        max_chars = context_window.positive? ? context_window : DEFAULT_CONTEXT_WINDOW

        description = SANITIZER.sanitize(work_package.description.to_s.gsub("<", " <"))
                               .gsub(/[ \t]+/, " ")
                               .gsub(/^ | $/, "")

        [work_package.subject, description].join("\n").strip[0, max_chars]
      end
    end
  end
end
