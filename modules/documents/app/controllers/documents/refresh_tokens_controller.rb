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

module Documents
  class RefreshTokensController < ApplicationController
    TOKEN_REFRESH_HEADER = "X-OpenProject-Token-Refresh"

    before_action :mark_response_as_token_refresh
    before_action :reject_stale_page_user
    before_action :find_project_by_project_id
    before_action :find_document
    before_action :authorize

    def create
      token_result = Documents::OAuth::TokenWithMetadataService.new(
        user: current_user,
        document: @document
      ).call

      if token_result.success?
        render json: token_result.result.slice(:encrypted_token, :expires_in_seconds), status: :ok
      else
        render json: { error: token_result.message }, status: :unprocessable_content
      end
    end

    private

    # The browser deletes its offline copy on a 403 or 404 only when this header is present. That guards
    # against an accidental 403 or 404 from something in front of the web server. It is not an authenticity check.
    def mark_response_as_token_refresh
      response.set_header(TOKEN_REFRESH_HEADER, "1")
    end

    def reject_stale_page_user
      head :unauthorized unless params[:user_id].to_s == current_user.id.to_s
    end

    def find_document
      @document = Document.where(project_id: @project.id).find(params[:document_id])
    end
  end
end
