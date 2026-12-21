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

class Journal < ApplicationRecord
  self.table_name = "journals"
  self.ignored_columns += ["activity_type"]

  include ::JournalChanges
  include ::JournalFormatter
  include ::Acts::Journalized::FormatHooks
  include Reactable

  # Inline attachments for Journal#notes aka comments
  acts_as_attachable view_permission: :view_work_packages,
                     add_on_new_permission: :add_work_package_comments,
                     add_on_persisted_permission: :edit_own_work_package_comments,
                     delete_permission: :edit_own_work_package_comments

  register_journal_formatter OpenProject::JournalFormatter::ActiveStatus
  register_journal_formatter OpenProject::JournalFormatter::AgendaItemDiff
  register_journal_formatter OpenProject::JournalFormatter::AgendaItemDuration
  register_journal_formatter OpenProject::JournalFormatter::AgendaItemPosition
  register_journal_formatter OpenProject::JournalFormatter::AgendaItemTitle
  register_journal_formatter OpenProject::JournalFormatter::AllocatedTime
  register_journal_formatter OpenProject::JournalFormatter::Attachment
  register_journal_formatter OpenProject::JournalFormatter::Categories
  register_journal_formatter OpenProject::JournalFormatter::Cause
  register_journal_formatter OpenProject::JournalFormatter::CustomComment
  register_journal_formatter OpenProject::JournalFormatter::CustomField
  register_journal_formatter OpenProject::JournalFormatter::Diff
  register_journal_formatter OpenProject::JournalFormatter::FileLink
  register_journal_formatter OpenProject::JournalFormatter::IgnoreNonWorkingDays
  register_journal_formatter OpenProject::JournalFormatter::Labels
  register_journal_formatter OpenProject::JournalFormatter::MeetingStartTime
  register_journal_formatter OpenProject::JournalFormatter::MeetingState
  register_journal_formatter OpenProject::JournalFormatter::MeetingWorkPackageId
  register_journal_formatter OpenProject::JournalFormatter::ObservedInVersions
  register_journal_formatter OpenProject::JournalFormatter::ParticipantChange
  register_journal_formatter OpenProject::JournalFormatter::ProjectPhaseActive
  register_journal_formatter OpenProject::JournalFormatter::ProjectPhaseDates
  register_journal_formatter OpenProject::JournalFormatter::ProjectPhaseDefinition
  register_journal_formatter OpenProject::JournalFormatter::ProjectPhaseStatus
  register_journal_formatter OpenProject::JournalFormatter::ProjectStatusCode
  register_journal_formatter OpenProject::JournalFormatter::PublicNamedAssociation
  register_journal_formatter OpenProject::JournalFormatter::ScheduleManually
  register_journal_formatter OpenProject::JournalFormatter::SubprojectNamedAssociation
  register_journal_formatter OpenProject::JournalFormatter::TargetVersions
  register_journal_formatter OpenProject::JournalFormatter::Template
  register_journal_formatter OpenProject::JournalFormatter::TimeEntryHours
  register_journal_formatter OpenProject::JournalFormatter::TimeEntryNamedAssociation
  register_journal_formatter OpenProject::JournalFormatter::Visibility
  register_journal_formatter OpenProject::JournalFormatter::WikiDiff

  # Attributes related to the cause are stored in a JSONB column so we can easily add new relations and related
  # attributes without a heavy database migration. Fields will be prefixed with `cause_` but are stored in the JSONB
  # hash without that prefix
  store_accessor :cause,
                 %i[
                   type
                   feature
                   import_history
                   work_package_id
                   changed_days
                   status_name
                   status_id
                   status_changes
                   category_ids
                   category_names
                   label_ids
                   label_names
                   meeting_id
                   source_meeting_id
                   outcome_id
                   message_id
                   sender_address
                 ],
                 prefix: true

  MEETING_CAUSE_TYPES = %w[
    meeting_agenda_item_added
    meeting_agenda_item_removed
    meeting_agenda_item_moved
    meeting_agenda_item_discussed
    meeting_outcome_recorded
  ].freeze

  SQUASHTM_CAUSE_TYPES = %w[
    squashtm_requirement_linked
    squashtm_requirement_unlinked
  ].freeze

  VALID_CAUSE_TYPES = (%w[
    category_deleted
    comment_retracted
    default_attribute_written
    email
    forum_message
    import
    label_deleted
    progress_mode_changed_to_status_based
    status_changed
    system_update
    total_percent_complete_mode_changed_to_work_weighted_average
    type_changed
    work_package_children_changed_times
    work_package_children_changed_values
    work_package_parent_changed_times
    work_package_parent_deleted
    work_package_predecessor_changed_times
    work_package_related_changed_times
    work_package_duplicate_closed
    working_days_changed
  ] + MEETING_CAUSE_TYPES + SQUASHTM_CAUSE_TYPES).freeze

  # Make sure each journaled model instance only has unique version ids
  validates :version, uniqueness: { scope: %i[journable_id journable_type] }
  validates :cause_type, inclusion: { in: VALID_CAUSE_TYPES, allow_blank: true }

  belongs_to :user
  belongs_to :journable, polymorphic: true
  # The data row references its journal. data_type is derived from journable_type so that preloading
  # can tell the data tables apart; the database deletes the data row along with the journal.
  attribute :data_type, :string
  belongs_to :data,
             polymorphic: true,
             foreign_key: :id,
             primary_key: :journal_id,
             foreign_type: :data_type,
             optional: true,
             autosave: false,
             inverse_of: false
  after_initialize :derive_data_type

  has_many :agenda_item_journals, class_name: "Journal::MeetingAgendaItemJournal", dependent: :delete_all
  has_many :participant_journals, class_name: "Journal::MeetingParticipantJournal", dependent: :delete_all
  has_many :section_journals, class_name: "Journal::MeetingSectionJournal", dependent: :delete_all
  has_many :outcome_journals, class_name: "Journal::MeetingOutcomeJournal", dependent: :delete_all
  has_many :attachable_journals, class_name: "Journal::AttachableJournal", dependent: :delete_all
  has_many :customizable_journals, class_name: "Journal::CustomizableJournal", dependent: :delete_all
  has_many :custom_comment_journals, class_name: "Journal::CustomCommentJournal", dependent: :delete_all
  has_many :project_phase_journals, class_name: "Journal::ProjectPhaseJournal", dependent: :delete_all
  has_many :storable_journals, class_name: "Journal::StorableJournal", dependent: :delete_all
  has_many :label_journals, class_name: "Journal::LabelJournal", dependent: :delete_all
  has_many :work_package_category_journals, class_name: "Journal::WorkPackageCategoryJournal", dependent: :delete_all
  has_many :work_package_version_journals, class_name: "Journal::WorkPackageVersionJournal", dependent: :delete_all
  # Row lifecycle is owned by work_package_version_journals above.
  # rubocop:disable Rails/HasManyOrHasOneDependent
  has_many :target_version_journals,
           -> { where(kind: "target") },
           class_name: "Journal::WorkPackageVersionJournal",
           inverse_of: :journal
  has_many :observed_in_version_journals,
           -> { where(kind: "observed_in") },
           class_name: "Journal::WorkPackageVersionJournal",
           inverse_of: :journal
  # rubocop:enable Rails/HasManyOrHasOneDependent

  has_many :notifications, dependent: :destroy

  include ::Scopes::Scoped

  scopes :with_sequence_version

  # Scopes to all journals excluding the initial journal - useful for change
  # logs like the history on issue#show
  scope :changing, -> { where(["version > 1"]) }

  scope :for_wiki_page, -> { where(journable_type: "WikiPage") }
  scope :for_work_package, -> { where(journable_type: "WorkPackage") }
  scope :for_meeting, -> { where(journable_type: "Meeting") }

  alias_attribute :internal, :restricted

  # In conjunction with the included Comparable module, allows comparison of journal records
  # based on their corresponding version numbers, creation timestamps and IDs.
  def <=>(other)
    [version, created_at, id].map(&:to_i) <=> [other.version, other.created_at, other.id].map(&:to_i)
  end

  # Returns whether the version has a version number of 1. Useful when deciding whether to ignore
  # the version during reversion, as initial versions have no serialized changes attached. Helps
  # maintain backwards compatibility.
  def initial?
    version < 2
  end

  # The anchor number for html output
  def anchor
    version - 1
  end

  # Possible shortcut to the associated project
  def project
    if journable.respond_to?(:project)
      journable.project
    elsif journable.is_a? Project
      journable
    end
  end

  def attachments_visible?(user = User.current)
    if internal?
      journable.attachments_visible?(user) && user.allowed_in_project?(:view_internal_comments, project)
    else
      journable.attachments_visible?(user)
    end
  end

  def attachments_deletable?(user = User.current)
    return false if modification_blocked?

    editable_by?(user)
  end

  def attachments_addable?(user = User.current)
    return false if modification_blocked?
    return super if new_record?

    editable_by?(user)
  end

  def visible?(user = User.current)
    if internal?
      journable.visible?(user) && user.allowed_in_project?(:view_internal_comments, project)
    else
      journable.visible?(user)
    end
  end

  def editable_by?(user)
    journable.journal_editable_by?(self, user)
  end

  def details
    get_changes
  end

  def new_value_for(prop)
    details[prop].last if details.key? prop
  end

  def old_value_for(prop)
    details[prop].first if details.key? prop
  end

  def previous
    predecessor
  end

  def successor
    return @successor if defined?(@successor)

    @successor = self.class
                     .where(journable_type:, journable_id:)
                     .where("#{self.class.table_name}.version > ?", version)
                     .order(version: :asc)
                     .first
  end

  # A noop journal comes from changes reverted within the aggregation window, or from a comment
  # emptied before Journal::CausedByCommentRetraction existed. Such old comments cannot be told
  # apart from reverted changes, so they were not migrated and still render as "changes retracted".
  def noop?
    (!notes || notes&.empty?) && get_changes.empty?
  end

  def has_cause?
    cause_type.present?
  end

  def has_unread_notifications_for_user?(user)
    # we optionally set the instance variable @unread_notifications in the ActivityEagerLoadingWrapper
    # in order to avoid N+1 queries
    if instance_variable_defined?(:@unread_notifications)
      @unread_notifications&.any? { |notification| notification.recipient_id == user.id }
    else
      notifications.where(read_ian: false, recipient_id: user.id).any?
    end
  end

  def predecessor
    return @predecessor if defined?(@predecessor)

    @predecessor = if initial?
                     nil
                   else
                     self.class
                       .where(journable_type:, journable_id:)
                       .where("#{self.class.table_name}.version < ?", version)
                       .order(version: :desc)
                       .first
                   end
  end

  def self.data_type_for(journable_type)
    @data_types ||= Hash.new { |types, type| types[type] = type.safe_constantize&.journal_class&.name }
    @data_types[journable_type]
  end

  private

  def derive_data_type
    return unless has_attribute?(:journable_type) && journable_type

    self.data_type = self.class.data_type_for(journable_type)
    clear_attribute_change(:data_type)
  end

  def has_file_links?
    journable.respond_to?(:file_links)
  end
end
