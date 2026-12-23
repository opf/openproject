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

namespace :redmine do
  namespace :email do
    desc <<~END_DESC
            Read an email from standard input.
      #{'      '}
            General options:
              unknown_user=ACTION      how to handle emails from an unknown user
                                       ACTION can be one of the following values:
                                       ignore: email is ignored (default)
                                       accept: accept as anonymous user
                                       create: create a user account
              no_permission_check=1    disable permission checking when receiving
                                       the email
      #{'      '}
            Issue attributes control options:
              project=PROJECT          identifier of the target project
              status=STATUS            name of the target status
              type=TYPE                name of the target type
              category=CATEGORY        name of the target category (deprecated, use categories)
              categories=CATEGORIES    names of the target categories, comma separated
              priority=PRIORITY        name of the target priority
              allow_override=ATTRS     allow email content to override attributes
                                       specified by previous options
                                       ATTRS is a comma separated list of attributes
      #{'      '}
            If you want to set default values for custom fields, set the value similar to
            the attributes above, using the name of the custom field as a key.
            Custom ields set this way can only contain characters valid for environment
            variables, i.e. no punctuation and no whitespace.
            Additionally, you need to set the list of the attributes set this way in the
            default_attributes list like this:
      #{'      '}
              default_attributes="CustomField1 CustomField2"
      #{'      '}
            Examples:
              # No project specified. Emails MUST contain the 'Project' keyword:
              rake redmine:email:read RAILS_ENV="production" < raw_email
      #{'      '}
              # Fixed project and default type specified, but emails can override
              # both type and priority attributes:
              rake redmine:email:read RAILS_ENV="production" \\
                              project=foo \\
                              type=bug \\
                              allow_override=type,priority < raw_email
    END_DESC

    task read: :environment do
      MailHandler.receive(STDIN.read, options_from_env)
    end

    desc <<~END_DESC
            Read emails from an IMAP server.
      #{'      '}
            General options:
              unknown_user=ACTION      how to handle emails from an unknown user
                                       ACTION can be one of the following values:
                                       ignore: email is ignored (default)
                                       accept: accept as anonymous user
                                       create: create a user account
              no_permission_check=1    disable permission checking when receiving
                                       the email
      #{'      '}
            Available IMAP options:
              host=HOST                IMAP server host (default: 127.0.0.1)
              port=PORT                IMAP server port (default: 143)
              ssl=SSL                  Use SSL? (default: false)
              username=USERNAME        IMAP account
              password=PASSWORD        IMAP password
              folder=FOLDER            IMAP folder to read (default: INBOX)
      #{'      '}
            Issue attributes control options:
              project=PROJECT          identifier of the target project
              status=STATUS            name of the target status
              type=TYPE                name of the target type
              category=CATEGORY        name of the target category (deprecated, use categories)
              categories=CATEGORIES    names of the target categories, comma separated
              priority=PRIORITY        name of the target priority
              allow_override=ATTRS     allow email content to override attributes
                                       specified by previous options
                                       ATTRS is a comma separated list of attributes
      #{'      '}
            If you want to set default values for custom fields, set the value similar to
            the attributes above, using the name of the custom field as a key.
            Custom ields set this way can only contain characters valid for environment
            variables, i.e. no punctuation and no whitespace.
            Additionally, you need to set the list of the attributes set this way in the
            default_attributes list like this:
      #{'      '}
              default_attributes="CustomField1 CustomField2"
      #{'      '}
            Processed emails control options:
              move_on_success=MAILBOX  move emails that were successfully received
                                       to MAILBOX instead of deleting them
              move_on_failure=MAILBOX  move emails that were ignored to MAILBOX
      #{'      '}
            Examples:
              # No project specified. Emails MUST contain the 'Project' keyword:
      #{'      '}
              rake redmine:email:receive_iamp RAILS_ENV="production" \\
                host=imap.foo.bar username=redmine@example.net password=xxx
      #{'      '}
      #{'      '}
              # Fixed project and default type specified, but emails can override
              # both type and priority attributes:
      #{'      '}
              rake redmine:email:receive_imap RAILS_ENV="production" \\
                host=imap.foo.bar username=redmine@example.net password=xxx ssl=1 \\
                project=foo \\
                type=bug \\
                allow_override=type,priority
    END_DESC

    task receive_imap: :environment do
      imap_options = {
        host: ENV.fetch("host", nil),
        port: ENV.fetch("port", nil),
        ssl: ActiveRecord::Type::Boolean.new.cast(ENV.fetch("ssl", true)),
        ssl_verification: ActiveRecord::Type::Boolean.new.cast(ENV.fetch("ssl_verification", true)),
        username: ENV.fetch("username", nil),
        password: ENV.fetch("password", nil),
        folder: ENV.fetch("folder", nil),
        move_on_success: ENV.fetch("move_on_success", nil),
        move_on_failure: ENV.fetch("move_on_failure", nil)
      }

      Redmine::IMAP.check(imap_options, options_from_env)
    end

    desc <<~END_DESC
            Read emails from an POP3 server.
      #{'      '}
            Available POP3 options:
              host=HOST                POP3 server host (default: 127.0.0.1)
              port=PORT                POP3 server port (default: 110)
              username=USERNAME        POP3 account
              password=PASSWORD        POP3 password
              apop=1                   use APOP authentication (default: false)
              delete_unprocessed=1     delete messages that could not be processed
                                       successfully from the server (default
                                       behavior is to leave them on the server)
      #{'      '}
            See redmine:email:receive_imap for more options and examples.
    END_DESC

    task receive_pop3: :environment do
      pop_options = { host: ENV.fetch("host", nil),
                      port: ENV.fetch("port", nil),
                      apop: ENV.fetch("apop", nil),
                      username: ENV.fetch("username", nil),
                      password: ENV.fetch("password", nil),
                      delete_unprocessed: ENV.fetch("delete_unprocessed", nil) }

      Redmine::POP3.check(pop_options, options_from_env)
    end

    desc <<~END_DESC
            Read emails from the Gmail API
      #{'      '}
            Available Gmail options:
              credentials=CREDENTIALS_FILE	Gmail Service Account Credentials File (JSON)
              username=EMAIL			          Email Address
              query=QUERY			              Gmail Query String
              read_on_failure=1             Mark email as read on failure
              max_emails=1000               Max num of emails to process
      #{'      '}
            See redmine:email:receive_gmail for more options and examples.
    END_DESC

    task receive_gmail: :environment do
      gmail_options = {
        credentials: ENV.fetch("credentials", nil),
        user_id: ENV.fetch("user_id", nil),
        query: ENV.fetch("query", nil),
        read_on_failure: ActiveRecord::Type::Boolean.new.cast(ENV.fetch("read_on_failure", 1)),
        max_emails: ENV.fetch("max_emails", 1000)
      }

      Redmine::Gmail.check(gmail_options, options_from_env)
    end

    desc "Send a test email to the user with the provided login name"
    task :test, [:login] => :environment do |_task, args|
      login = args[:login]
      if login.blank?
        abort I18n.t(:notice_email_error,
                     default: "Please include the user login to test with. Example: redmine:email:test[example-login]")
      end

      user = User.find_by_login(login)
      unless user && user.logged?
        abort I18n.t(:notice_email_error, default: "User with login '#{login}' not found")
      end

      ActionMailer::Base.raise_delivery_errors = true

      begin
        UserMailer.test_mail(user).deliver_now
        puts I18n.t(:notice_email_sent, value: user.mail)
      rescue StandardError => e
        abort I18n.t(:notice_email_error, e.message)
      end
    end

    private

    def options_from_env
      { issue: issue_defaults_from_env }.tap do |options|
        %w[allow_override unknown_user no_permission_check].each do |key|
          options[key.to_sym] = ENV[key] if ENV[key]
        end
      end
    end

    def issue_defaults_from_env
      fields = ENV.fetch("default_fields", "").split
      fields |= %w[project status type category categories priority assigned_to version target_versions]
      fields.each_with_object({}) do |field, issue|
        issue[field.to_sym] = ENV[field] if ENV[field].present?
      end
    end
  end
end
