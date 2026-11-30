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

module Wikis
  class WikiPagesController < ApplicationController
    include Layout
    include OpTurbo::ComponentStream
    include PaginationHelper

    before_action :load_query, :load_wiki_pages
    no_authorization_required! :index

    menu_item :wikis

    def index
      respond_to do |format|
        format.html do
          render locals: { menu_name: project_or_global_menu }
        end
        format.turbo_stream do
          replace_via_turbo_stream component: Wikis::WikiPages::IndexResultsComponent.new(wiki_pages: @wiki_pages,
                                                                                          pagination: @pagination)
          turbo_streams << turbo_stream.push_state(current_state)
          render turbo_stream: resolve_turbo_streams
        end
      end
    end

    private

    def current_state
      state = params.permit(:controller, :action, :filters, :query_id, :per_page)
      state[:page] = @pagination.page if @pagination.page > 1
      url_for(state)
    end

    def load_query
      @query = ParamsToQueryService.new(
        WikiPage,
        current_user,
        query_class: Queries::Wikis::WikiPages::WikiPageQuery
      ).call(params)
      @query.query_id = params[:query_id]
    end

    def load_wiki_pages
      scope = @query.results.preload(:parent, wiki: :project)
      @pagination, @wiki_pages = paginate_scope(scope, recover_last_page: true)
    end
  end
end
