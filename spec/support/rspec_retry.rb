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

require "rspec/retry"
require "retriable"

##
# Enable specs to mark metadata retry: <count> to retry that given example
# immediately after it fails.
#
# This DOES NOT retry all specs by default.
RSpec.configure do |config|
  ##
  # Print verbose information on when an example is being retried
  # and print the exception that causes a retry
  config.verbose_retry = true
  config.display_try_failure_messages = true

  ##
  # By default, do not retry specs
  config.default_retry_count = 0

  ##
  # Retry JS feature specs, but not during single runs
  if ENV["CI"]
    config.around :each, :js do |ex|
      ex.run_with_retry retry: ENV["RSPEC_RETRY_RETRY_COUNT"].to_i
    end

    config.retry_callback = proc do |example|
      next unless example.metadata[:js]

      driver = Capybara.current_session.driver
      driver.browser.restart if driver.is_a?(Capybara::Cuprite::Driver)
    end
  end
end

##
# Allow specific code blocks to retry on specific errors
Retriable.configure do |c|
  # Setting intervals overrides `tries`, `base_interval`, `max_interval`,
  # `rand_factor`, and `multiplier` parameters and thus ruins the benefit of
  # calling `retry_block` with `args: { tries: _ }` argument.
  #
  # Prefer setting `base_interval`, `max_interval`, `rand_factor`, and
  # `multiplier` instead to keep the benefit of `args: { tries: _ }` argument.
  #
  # This will generate the following intervals: [0.5, 0.75, 1.125, ~1.7, ~2.5, ~3.8, ...]
  c.base_interval = 0.5
  c.multiplier = 1.5
  c.rand_factor = 0.0
end

##
# Helper to pass options to retriable while logging
# failures
def retry_block(args: {}, screenshot: false, &)
  return yield if ENV["RSPEC_RETRY_RETRY_COUNT"] == "0"

  log_errors = Proc.new do |exception, try, elapsed_time, next_interval|
    max_tries = args[:tries] || Retriable.config.tries
    exception_source_lines = backtrace_up_to_spec_file(exception)
    next_try_message = next_interval ? "waiting #{next_interval} seconds until the next try" : "it was the last try"
    # use stderr directly to prevent having StructuredWarnings::StandardWarning
    # messy and useless output
    $stderr.puts <<~MSG # rubocop:disable Style/StderrPuts
      -- rspec-retry: failed try #{try} of #{max_tries} max --
      #{exception.class}: '#{exception.message}'
      occurred on #{exception_source_lines.first}
      backtrace:
      #{exception_source_lines.map { "  #{it}" }.join("\n")}
      ran #{try} #{'try'.pluralize(try)} in #{elapsed_time} seconds, #{next_try_message}.
      --
    MSG

    if screenshot
      begin
        Capybara::Screenshot.screenshot_and_save_page
      rescue StandardError => e
        warn "Failed to take screenshot in retry_block: #{e} #{e.message}"
      end
    end
  end

  # By default retry_block works with StandardError, but the ExpectationNotMetError is
  # not inherited from StandardError. Adding the RSpec::Expectations::ExpectationNotMetError
  # will makes sure we retry if an expectation fails inside the retry_block.
  args[:on] ||= [StandardError, RSpec::Expectations::ExpectationNotMetError]

  Retriable.retriable(on_retry: log_errors, **args, &)
end

def backtrace_up_to_spec_file(exception)
  exception.backtrace
    .filter { |line| line.start_with?(Rails.root.to_s) }
    .grep_v(%r[/spec/support/shared/with_(mail|direct_uploads)])
    .grep_v(%r[#{Rails.root.join('bin')}])
end
