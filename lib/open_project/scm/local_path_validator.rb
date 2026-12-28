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

module OpenProject
  module SCM
    module LocalPathValidator
      module_function

      def points_to_openproject_directory?(value)
        path = local_path(value)
        return false if path.blank?

        resolved = resolve_symlinks(path)
        forbidden_roots.any? { |root| path_within_root?(resolved, resolve_symlinks(root)) }
      end

      def outside_allowed_roots?(value, allowed_roots)
        return false if value.blank? || remote_url?(value)

        path = local_path(value)
        return true if path.blank?

        resolved = resolve_symlinks(path)
        allowed_roots.compact_blank.none? do |root|
          path_within_root?(resolved, resolve_symlinks(File.expand_path(root)))
        end
      end

      def remote_url?(value)
        URI.parse(value).scheme.to_s.downcase.match?(/\A(https?|git|svn(\+.+)?)\z/)
      rescue URI::Error
        false
      end

      def local_path(value)
        return if value.blank?

        raw_path = begin
          parsed = URI.parse(value)
          case parsed.scheme&.downcase
          when nil
            # Bare absolute path or an authority-relative reference such as
            # ///path, which Ruby's URI library sometimes rejects as invalid.
            value
          when "http", "https", "git", "svn", /\Asvn\+/
            nil
          else
            # file:////path gives parsed.path = "//path"; we normalize below.
            # Git and Subversion percent-decode file URLs once before opening them.
            URI.decode_uri_component(parsed.path)
          end
        rescue URI::Error
          # Malformed URI – treat as a raw string rather than silently ignoring
          # it, so that inputs like ///path cannot bypass the check.
          value
        end

        return if raw_path.blank?

        # Collapse any run of leading slashes down to exactly one.
        #
        # POSIX allows "//" at the start of a path to have
        # implementation-defined meaning, and three or more leading slashes
        # are equivalent to one.  In practice File.expand_path preserves "//",
        # so "//path" would not match against the "/path"-rooted forbidden
        # roots.  Normalizing here closes the remaining bypass vectors:
        #
        #   ///app/repos/foo     (URI::Error rescue path)
        #   file:////app/repos/foo  (parsed.path == "//app/repos/foo")
        #   //app/repos/foo      (double-slash bare path)
        normalized = raw_path.sub(/\A\/{2,}/, "/")

        File.expand_path(normalized)
      rescue ArgumentError
        nil
      end

      def forbidden_roots
        roots = [
          OpenProject::Configuration.scm_local_checkout_path,
          OpenProject::Configuration.attachments_storage_path.to_s,
          Repository::Git.managed_root,
          Repository::Subversion.managed_root
        ]

        roots.compact_blank.map { |root| File.expand_path(root) }.uniq
      end

      def path_within_root?(path, root)
        path == root || path.start_with?(File.join(root, ""))
      end

      def resolve_symlinks(path)
        pathname = Pathname(path)
        existing = pathname.ascend.find(&:exist?)
        (existing.realpath + pathname.relative_path_from(existing)).to_s
      rescue SystemCallError
        path
      end
    end
  end
end
