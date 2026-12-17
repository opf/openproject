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

FactoryBot.define do
  factory :journal do
    user factory: :user
    created_at { Time.zone.now }
    updated_at { created_at }
    sequence(:version, 1)

    # The data row references its journal, so it is written after the journal. Its validity period
    # and updated_at default to those of the journal.
    transient do
      data { nil }
      validity_period { created_at..Float::INFINITY }
    end

    callback(:after_build, :after_stub) do |journal, evaluator|
      if (data = evaluator.data)
        journal.data_type = data.class.name
        journal.clear_attribute_changes([:data_type])
        journal.association(:data).target = data
      end
    end

    callback(:after_create) do |journal, evaluator|
      next unless (data = evaluator.data)

      # If there is a predecessor to the newly created journal, end its validity period at the
      # creation time of the new journal.
      predecessor = Journal.where(journable_id: journal.journable_id,
                                  journable_type: journal.journable_type,
                                  version: journal.version - 1)
      data.class
          .where(journal_id: predecessor.select(:id))
          .where("upper_inf(validity_period)")
          .update_all(["validity_period = tstzrange(lower(validity_period), ?)", journal.created_at])

      data.journal = journal
      # Journals created without a journable still need one on their data row. The journal's own
      # id keeps the validity periods of such journals apart.
      data.journable_id = journal.journable_id || journal.id
      data.validity_period ||= evaluator.validity_period
      data.updated_at ||= journal.updated_at
      data.save!

      # The target set on build counts as stale once the journal has its id.
      journal.association(:data).target = data
    end

    factory :work_package_journal, class: "Journal" do
      journable_type { "WorkPackage" }

      transient do
        data { build(:journal_work_package_journal) } # rubocop:disable FactoryBot/FactoryAssociationWithStrategy
      end

      callback(:after_stub) do |journal, options|
        journal.journable ||= options.journable || build_stubbed(:work_package)
      end
    end

    factory :wiki_page_journal, class: "Journal" do
      journable_type { "WikiPage" }
      transient do
        data { build(:journal_wiki_page_journal) } # rubocop:disable FactoryBot/FactoryAssociationWithStrategy
      end

      callback(:after_stub) do |journal, options|
        journal.journable ||= options.journable || build_stubbed(:wiki_page)
      end
    end

    factory :message_journal, class: "Journal" do
      journable_type { "Message" }

      transient do
        data { build(:journal_message_journal) } # rubocop:disable FactoryBot/FactoryAssociationWithStrategy
      end

      callback(:after_stub) do |journal, options|
        journal.journable ||= options.journable || build_stubbed(:message)
      end
    end

    factory :news_journal, class: "Journal" do
      journable_type { "News" }

      transient do
        data { build(:journal_news_journal) } # rubocop:disable FactoryBot/FactoryAssociationWithStrategy
      end

      callback(:after_stub) do |journal, options|
        journal.journable ||= options.journable || build_stubbed(:news)
      end
    end

    factory :project_journal, class: "Journal" do
      journable factory: :project
      transient do
        data { build(:journal_project_journal) } # rubocop:disable FactoryBot/FactoryAssociationWithStrategy
      end

      callback(:after_stub) do |journal, options|
        journal.journable ||= options.journable || build_stubbed(:project)
      end
    end

    factory :time_entry_journal, class: "Journal" do
      journable_type { "TimeEntry" }
      transient do
        data { build(:journal_time_entry_journal) } # rubocop:disable FactoryBot/FactoryAssociationWithStrategy
      end

      callback(:after_stub) do |journal, options|
        journal.journable ||= options.journable || build_stubbed(:time_entry)
      end
    end
  end
end
