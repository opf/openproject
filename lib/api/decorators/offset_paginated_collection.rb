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

module API
  module Decorators
    class OffsetPaginatedCollection < ::API::Decorators::Collection
      include ::API::Utilities::UrlPropsParsingHelper

      def self.per_page_default(_relation)
        ::Pagination::DEFAULT_PAGE_SIZE
      end

      def initialize(models, self_link:, current_user:, query_params: {}, page: nil, per_page: nil, groups: nil)
        @self_link_base = self_link
        @query_params = query_params
        @page = page.to_i > 0 ? page.to_i : 1
        @per_page = resulting_page_size(per_page, models)

        full_self_link = make_page_link(page: @page, page_size: @per_page)
        paged = paged_models(models)

        super(paged, total_count(models), self_link: full_self_link, current_user:, groups:)
      end

      link :jumpTo do
        {
          href: make_page_link(page: "{offset}", page_size: @per_page),
          templated: true
        }
      end

      link :changeSize do
        {
          href: make_page_link(page: @page, page_size: "{size}"),
          templated: true
        }
      end

      link :previousByOffset do
        next unless @page > 1

        {
          href: make_page_link(page: @page - 1, page_size: @per_page)
        }
      end

      link :nextByOffset do
        next if (@page * @per_page) >= @total

        {
          href: make_page_link(page: @page + 1, page_size: @per_page)
        }
      end

      property :page_size,
               exec_context: :decorator,
               getter: ->(*) { @per_page }

      property :offset,
               exec_context: :decorator,
               getter: ->(*) { @page }

      protected

      def total_count(models)
        models.count(:id)
      end

      private

      def make_page_link(page:, page_size:)
        "#{@self_link_base}?#{href_query(page, page_size)}"
      end

      def href_query(page = @page, page_size = @per_page)
        query_params(page, page_size).to_query
      end

      def query_params(page = @page, page_size = @per_page)
        @query_params.merge(offset: page, pageSize: page_size)
      end

      def paged_models(models)
        return models.none if @per_page.zero?

        page = models.offset(::Pagination.row_offset(@page, @per_page)).limit(@per_page)
        eager_load_for_element_decorator? ? eager_loaded_paged_models(page) : page
      end

      def eager_loaded_paged_models(models)
        # Whenever eager loading and limit is combined, rails switches to issuing two SQL statement.
        # This is done to avoid the potential duplicate records added by a 'LEFT JOIN' messing with the LIMIT.
        # What is unfortunate is that both statements will have the complete where conditions included.
        # This can be quite costly, especially when the where conditions are complex.
        # To avoid this, we fetch the ids and then fetch the actual records reapplying the order.
        ids = models.pluck(:id)

        models
          .model
          .where(id: ids)
          .eager_load(element_decorator.to_eager_load)
          .preload(element_decorator.to_preload)
          .order(*models.order_values)
      end

      def eager_load_for_element_decorator?
        element_decorator.to_eager_load.present? || element_decorator.to_preload.present?
      end
    end
  end
end
