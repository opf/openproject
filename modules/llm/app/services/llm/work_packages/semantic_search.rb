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
    module SemanticSearch
      ENTERPRISE_FEATURE = :semantic_search
      QUERY_EMBEDDING_TIMEOUT = 3.seconds

      def self.available?
        return false unless EnterpriseToken.allows_to?(ENTERPRISE_FEATURE)
        return false unless runtime.ready?

        active_semantic_index&.searchable? || false
      end

      # Memoized per request: availability check and embedding share one resolution.
      def self.runtime
        RequestStore.fetch(:semantic_search_runtime) { Llm::Runtime.for(:semantic_search) }
      end

      # Memoized per request: the query filter and the similarity sort both need it.
      def self.query_vector(query, timeout: QUERY_EMBEDDING_TIMEOUT)
        RequestStore.fetch([:semantic_search_query_vector, query]) { fetch_query_vector(query, timeout) }
      end

      # The index query embedding and result ranking run against.
      def self.active_semantic_index
        RequestStore.fetch(:semantic_search_active_index) { SemanticIndex.active }
      end

      private_class_method def self.fetch_query_vector(query, timeout)
        return if query.blank?
        return unless available?

        embed(query, timeout)
      end

      private_class_method def self.embed(query, timeout)
        vector = runtime.embed(query,
                               dimensions: active_semantic_index.requested_dimensions,
                               timeout: timeout.to_f,
                               max_retries: 0).vectors
        WorkPackageEmbedding.vector_literal(vector) if vector.present?
      rescue Llm::Errors::Error
        nil
      end
    end
  end
end
