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

##
# Intended to be used by the ApplicationController to provide login/logout helpers
module Accounts::CurrentUser
  extend ActiveSupport::Concern

  included do
    helper_method :current_user
  end

  protected

  def current_user
    User.current
  end

  def user_setup
    # Find the current user
    User.current = find_current_user
  end

  # check if login is globally required to access the application
  def check_if_login_required
    # no check needed if user is already logged in
    return true if current_user.logged?

    require_login if Setting.login_required?
  end

  # Returns the current user or nil if no user is logged in
  # and starts a session if needed
  def find_current_user
    %i[
      current_api_key_user
      current_session_user
      current_autologin_user
      current_rss_key_user
    ].each do |method|
      user = send(method)
      next unless user&.logged? && user.active?

      @api_key_authenticated = method == :current_api_key_user
      return user
    end

    nil
  end

  def current_session_user
    return if session[:user_id].nil?

    user = User.active.find_by(id: session[:user_id])
    invalidate_stale_session if user.nil?
    user
  end

  def invalidate_stale_session
    reset_session
    clear_site_data
  end

  # Actively expire our local storage when logging out actively
  # We cannot use all features of the header:
  # - "cache": This freezes Chrome until the cache is cleared, possibly for minutes in my testing
  # (https://crbug.com/40233601).
  #
  # - "cookies": The browser removes the cookies of the full main domain that we may have no control over.
  #
  # In a relative URL root, we would also clean related paths when clearing "storage", so we can't even do that there.
  def clear_site_data
    return if OpenProject::Configuration.rails_relative_url_root.present?

    response.headers["Clear-Site-Data"] = '"storage"'
  end

  def current_autologin_user
    return unless Setting::Autologin.enabled?

    autologin_cookie_name = OpenProject::Configuration["autologin_cookie_name"]
    token = Token::AutoLogin.find_valid_token cookies[autologin_cookie_name]
    if token.present?
      session[:autologin_token_id] = token.id
      login_user(token.user)
      token.user
    else
      cookies.delete(autologin_cookie_name)
      nil
    end
  end

  def current_rss_key_user
    if params[:format] == "atom" && params[:key] && accept_rss_key_auth_actions.include?(action_name)
      # RSS key authentication does not start a session
      User.find_by_rss_key(params[:key])
    end
  end

  def current_api_key_user
    return unless Setting.api_tokens_enabled? && api_key_auth_format?

    key = api_key_from_request
    return unless key && accept_api_key_auth_actions.include?(action_name)

    User.find_by_api_key(key)
  end

  # Sets the logged in user
  def logged_user=(user)
    if user&.is_a?(User)
      login_user(user)
    else
      logout_user
    end
  end

  # Logout the current user
  def logout_user
    ::Users::LogoutService
      .new(controller: self)
      .call!(current_user)
  end

  # Redirect the user according to the logout scheme
  def perform_post_logout(prev_session, prev_user)
    # First, check if there is an SLO callback for a given
    # omniauth provider of the user
    provider = ::OpenProject::Plugins::AuthPlugin.login_provider_for(prev_user)
    if provider && (callback = provider[:single_sign_out_callback])
      instance_exec prev_session, prev_user, &callback
      return if performed?
    end

    # Otherwise, if there is an omniauth direct login
    # and we're not logging out globally, ensure the
    # user does not get re-logged in
    if Setting.login_required? && omniauth_direct_login?
      flash.now[:notice] = I18n.t :notice_logged_out
      render :exit, locals: { instructions: :after_logout }
      return
    end

    redirect_to(home_url) unless performed?
  end

  # Login the current user
  def login_user(user)
    ::Users::LoginService
      .new(user:, controller: self, request:)
      .call!
  end

  def require_login
    unless current_user.logged?

      respond_to do |format|
        format.any(:html, :atom) do
          # Ensure we reset the session to terminate any old session objects
          # but ONLY for html requests to avoid double-resetting sessions
          reset_session

          redirect_to main_app.signin_path(signin_params)
        end

        format.any(:xml, :js, :json, :turbo_stream) do
          head :unauthorized, "WWW-Authenticate" => www_authenticate_header
        end

        format.md { render_markdown_login_required }

        format.all { head :not_acceptable }
      end
      return false
    end
    true
  end

  def render_markdown_login_required
    response.headers["WWW-Authenticate"] = www_authenticate_header
    render markdown: I18n.t(:text_markdown_login_required), status: :unauthorized
  end

  def www_authenticate_header
    OpenProject::Authentication::WWWAuthenticate.response_header(env: request.env)
  end

  def require_admin
    return unless require_login

    render_403 unless current_user.admin?
  end

  def signin_params
    back_url = login_back_url

    # Do not pass home path as a back_url
    # as we want after_login_default_redirect_url to take effect
    if back_url == home_url
      {}
    else
      { back_url: }
    end
  end
end
