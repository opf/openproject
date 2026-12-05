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

# Wrapper for Ferrum's `page.driver.current_page.network.wait_idle`
# Used to wait for Network traffic to become idle, helping
# in specs where AJAX requests are performed by angular components.
# This is especially helpful as it doesn't depend on DOM elements
# being present or gone. Instead the execution is halted until
# requested data is done being fetched.
def wait_for_network_idle(...)
  if using_cuprite?
    page.driver.current_page.network.wait_idle(...)
  else
    warn_about_cuprite_helper_misuse(:wait_for_network_idle)
  end
end

# Takes the above `wait_for_network_idle` a step further by waiting
# for the page to be reloaded after some triggering action.
def wait_for_reload(timeout = 1)
  if using_cuprite?
    page.driver.current_page.await_navigation(watch: timeout, timeout:) { nil }
  else
    warn_about_cuprite_helper_misuse(:wait_for_reload)
  end
end

def warn_about_cuprite_helper_misuse(method_name)
  # Don't bloat the output of the CI
  return if ENV["CI"]

  stack = caller(2)
  cause = [stack[0], stack.find { |line| line["_spec.rb:"] }].uniq.join(" … ")
  warn "#{method_name} used in spec not using cuprite (#{cause})"
end

# Holds the first browser request to `path` until the block continues it.
# Yields a queue; `held.pop(timeout: ...)` returns the Ferrum request, and
# `request.continue` releases it. Requests still queued when the block
# ends are continued.
def hold_requests(path)
  held = Queue.new
  holding = Concurrent::AtomicBoolean.new(true)
  begin
    ferrum_page = page.driver.current_page
    ferrum_page.network.intercept
    ferrum_page.on(:request) { |request| hold_or_continue(request, path, holding, held) }
    yield held
  ensure
    holding.make_false
    held.pop(true).continue until held.empty?
  end
end

def hold_or_continue(request, path, holding, held)
  if holding.true? && URI(request.url).path == path
    holding.make_false
    # Ferrum continues a request that no handler marked as handled, which would
    # release it before the block gets to look at it.
    request.status = :held
    held << request
  else
    request.continue
  end
end

# Ferrum is yet support `fill_options` as a Hash
def clear_input_field_contents(input_element)
  if input_element.is_a? String
    input_element = find_field(input_element)
  end

  return unless input_element.value.length.positive?

  # Move to the end of the input field and then backspace to clear the field.
  rights = Array.new(input_element.value.length, :right)
  backspaces = Array.new(input_element.value.length, :backspace)
  input_element.native.node.type(*rights)
  input_element.native.node.type(*backspaces)
end

def send_keys_without_click(element, *keys)
  return element.send_keys(*keys) unless using_cuprite?

  element.native.node.focus
  page.driver.current_page.keyboard.type(*keys)
end

def wait_for_request(url_pattern, method: "GET", wait: Capybara.default_max_wait_time)
  return yield unless using_cuprite?

  page.driver.current_page.network.clear(:traffic)
  result = yield

  page.document.synchronize(wait) do
    requested = page.driver.current_page.network.traffic.any? do |exchange|
      exchange.finished? && exchange.request&.method == method && exchange.request.url.match?(url_pattern)
    end
    raise Capybara::ExpectationNotMet, "Expected a finished #{method} request to #{url_pattern.inspect}" unless requested
  end

  result
end

# Waits for CKEditor to be fully initialized.
#
# CKEditor is an Angular component (`opce-ckeditor-augmented-textarea`)
# that initializes asynchronously after its container is inserted into the DOM
# (e.g. via a Turbo Stream). The `.ck-content` element only appears once the
# editor instance is fully created, so waiting for it is a reliable readiness signal.
#
# Uses a generous timeout because Angular bootstrap + CKEditor init can be slow on CI.
#
# @example
#   wait_for_turbo_stream { description_field.open_field }
#   wait_for_ckeditor
#   wait_for_turbo_stream { description_field.fill_and_submit_value(...) }
#
def wait_for_ckeditor(wait: 20)
  expect(page).to have_css(".ck-content", wait:)
end

def using_cuprite?
  Capybara.javascript_driver == :better_cuprite_en
end
