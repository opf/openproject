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

require "rack_session_access/capybara"
require "retriable"

module AuthenticationHelpers
  def self.included(base)
    base.extend(ClassMethods)
  end

  def login_as(user)
    if is_a?(RSpec::Rails::FeatureExampleGroup)
      # If we want to mock having finished the login process
      # we must set the user_id in rack.session accordingly
      # Otherwise e.g. calls to Warden will behave unexpectedly
      # as they will login AnonymousUser
      if using_cuprite? && js_enabled?
        page.driver.browser.cookies.set(
          name: OpenProject::Configuration["session_cookie_name"],
          value: session_value_for(user).to_s
        )
      else
        set_rack_session_with_retry(session_value_for(user))
      end
    elsif is_a?(RSpec::Rails::ControllerExampleGroup)
      session[:updated_at] = Time.current
    end

    allow(RequestStore).to receive(:[]).and_call_original
    allow(RequestStore).to receive(:[]).with(:current_user).and_return(user)
  end

  def login_with(login, password, autologin: false, visit_signin_path: true)
    visit signin_path if visit_signin_path

    wait_for_login_submission do
      within_test_selector("user-login--form") do
        fill_in "username", with: login
        fill_in "password", with: password
        if autologin
          autologin_label = I18n.t("users.autologins.prompt",
                                   num_days: I18n.t("datetime.distance_in_words.x_days", count: Setting.autologin))
          check autologin_label
        end

        click_button I18n.t(:button_login), type: "submit"
      end
    end
  end

  def logout
    # There are a select number of specs that rely on some implementation detail
    # of `visit signout_path` that a cookie clear just doesn't cut.
    if !using_cuprite? || RSpec.current_example.metadata[:signout_via_visit]
      visit signout_path
    else
      page.driver.browser.cookies.clear
    end

    # The login_as method call short circuits the login by mocking the current user.
    # Thus logging out should also reset the login mock in order to make the logout complete.
    allow(RequestStore).to receive(:[]).and_call_original
  end

  # Chrome reports a node that went stale mid-command as an unhandled
  # inspector error, which selenium-webdriver surfaces as UnknownError
  # rather than StaleElementReferenceError, so Capybara's synchronize
  # does not retry it.
  STALE_PAGE_ERRORS = {
    Selenium::WebDriver::Error::StaleElementReferenceError => nil,
    Selenium::WebDriver::Error::UnknownError => /Node with given id does not belong to the document/
  }.freeze
  private_constant :STALE_PAGE_ERRORS

  private

  def wait_for_login_submission
    if using_cuprite?
      yield
      wait_for_network_idle
    elsif page.driver.is_a?(Capybara::Selenium::Driver)
      # The login form submits as a full page load, which Selenium's click does
      # not wait for. A navigation started right after races the POST and makes
      # it fail the CSRF check.
      page.execute_script("document.body.dataset.loginSubmitting = 'true'")
      yield
      expect(page).to have_no_css("body[data-login-submitting]")
    else
      yield
    end
  end

  # set_rack_session drives a real form on /rack_session: it submits the
  # form and immediately reads the page text to confirm the update. Under
  # Selenium that read can resolve the body node just before the submit's
  # navigation lands and then read it just after, hitting a stale node.
  # Writing the session data again is idempotent, so the whole call is
  # retried a bounded number of times. Retriable is called directly rather
  # than through retry_block because the latter no-ops under
  # RSPEC_RETRY_RETRY_COUNT=0, which is where this race bites most.
  def set_rack_session_with_retry(session_value)
    Retriable.retriable(tries: 3, on: STALE_PAGE_ERRORS) do
      page.set_rack_session(session_value)
    end
  end

  def js_enabled?
    RSpec.current_example.metadata[:js]
  end

  def session_value_for(user)
    { user_id: user.id, updated_at: Time.current }
  end

  module ClassMethods
    # Sets the current user.
    #
    # Will make the return value available in the specs as +current_user+ (using
    # a let block) and treat that user as the one currently being logged in.
    #
    # @block [Proc] The user to log in.
    def current_user(&)
      let(:current_user, &)

      before { login_as current_user }
    end

    # Sets the current user.
    #
    # This is the shared_let version of +current_user+, meaning the user is
    # created only once.
    #
    # Will make the return value available in the specs as +current_user+ (using
    # a shared_let block) and treat that user as the one currently being logged
    # in.
    #
    # @block [Proc] The user to log in.
    def shared_current_user(&)
      shared_let(:current_user, &)

      before { login_as current_user }
    end
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelpers
end
