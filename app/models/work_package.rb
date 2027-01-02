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

class WorkPackage < ApplicationRecord
  include WorkPackage::SemanticIdentifier
  include WorkPackage::Validations
  include WorkPackage::SchedulingRules
  include WorkPackage::StatusTransitions
  include WorkPackage::AskBeforeDestruction
  include WorkPackage::TimeEntriesCleaner
  include WorkPackage::Ancestors
  include WorkPackage::Automatable
  include WorkPackage::Hooks
  include WorkPackage::Origin
  # Must stay above WorkPackage::Journalized: its after_save persists the
  # version rows that the journal snapshot then reads.
  include WorkPackage::Versions
  include WorkPackage::Categories
  include WorkPackages::DerivedDates
  include WorkPackages::Relations
  include ::Scopes::Scoped
  include HasMembers
  include Remindable
  include Labelable

  include OpenProject::Journal::AttachmentHelper

  AVAILABLE_CUSTOM_FIELDS_CACHE_PREFIX = "work_package_custom_fields_"
  DONE_RATIO_OPTIONS = %w[field status].freeze
  TOTAL_PERCENT_COMPLETE_MODE_OPTIONS = %w[work_weighted_average simple_average].freeze

  belongs_to :project
  belongs_to :type
  belongs_to :status, class_name: "Status"
  belongs_to :author, class_name: "User"
  belongs_to :reporter, class_name: "User", optional: true
  belongs_to :assigned_to, class_name: "Principal", optional: true
  belongs_to :responsible, class_name: "Principal", optional: true
  belongs_to :project_phase_definition, class_name: "Project::PhaseDefinition", optional: true
  belongs_to :priority, class_name: "IssuePriority"
  belongs_to :category, class_name: "Category", optional: true

  has_many :time_entries, dependent: :delete_all, inverse_of: :entity, as: :entity
  has_many :file_links, dependent: :delete_all, class_name: "Storages::FileLink", as: :container
  has_many :external_links, dependent: :delete_all, inverse_of: :work_package
  has_many :storages, through: :project

  has_and_belongs_to_many :changesets, -> { # rubocop:disable Rails/HasAndBelongsToMany
    order("#{Changeset.table_name}.committed_on ASC, #{Changeset.table_name}.id ASC")
  }

  has_and_belongs_to_many :github_pull_requests # rubocop:disable Rails/HasAndBelongsToMany

  has_many :meeting_agenda_items, dependent: :nullify
  has_many :meeting_outcomes, dependent: :nullify
  # The MeetingAgendaItem has a default order, but the ordered field is not part of the select
  # that retrieves the meetings, hence we need to remove the order.
  has_many :meetings, -> { unscope(:order).distinct }, through: :meeting_agenda_items, source: :meeting

  scope :recently_updated, -> {
    order(updated_at: :desc)
  }

  scope :visible, ->(user = User.current) { allowed_to(user, :view_work_packages) }

  scope :in_status, ->(*args) do
    where(status_id: (args.first.respond_to?(:id) ? args.first.id : args.first))
  end

  scope :for_projects, ->(projects) {
    where(project_id: projects)
  }

  scope :changed_since, ->(changed_since) {
    if changed_since
      where(["#{WorkPackage.table_name}.updated_at >= ?", changed_since])
    end
  }

  scope :with_status_open, -> { where(status: Status.not_closed) }
  scope :with_status_to_do, -> { where(status: Status.to_do) }
  scope :with_status_in_progress, -> { where(status: Status.in_progress) }
  scope :with_status_closed, -> { where(status: Status.closed) }

  scope :with_limit, ->(limit) {
    limit(limit)
  }

  scope :on_active_project, -> {
    includes(:status, :project, :type)
      .where(projects: { active: true })
  }

  scope :with_query, ->(query) {
    where(query.statement)
  }

  scope :with_author, ->(author) {
    where(author_id: author.id)
  }

  scopes :covering_dates_or_days_of_week,
         :allowed_to,
         :allowed_to_via_share_only,
         :for_scheduling,
         :include_derived_dates,
         :involving_user,
         :left_join_self_and_descendants,
         :relatable,
         :directly_related

  acts_as_watchable(permission: :view_work_packages)

  after_validation :set_attachments_error_details,
                   if: lambda { |work_package| work_package.errors.messages.has_key? :attachments }
  before_save :close_duplicates, :update_done_ratio_from_status
  before_create :default_assign

  acts_as_customizable validate_on: :saving_custom_fields

  acts_as_searchable columns: ["subject",
                               "#{table_name}.description",
                               {
                                 name: "#{Journal.table_name}.notes",
                                 scope: -> {
                                   Journal.for_work_package
                                          .where("journable_id = #{table_name}.id")
                                          .where(internal_journals_visible_condition)
                                 }
                               }],
                     tsv_columns: [
                       {
                         table_name: Attachment.table_name,
                         column_name: "fulltext",
                         normalization_type: :text,
                         scope: -> { Attachment.where(container_type: name).where("container_id = #{table_name}.id") }
                       },
                       {
                         table_name: Attachment.table_name,
                         column_name: "file",
                         normalization_type: :filename,
                         scope: -> { Attachment.where(container_type: name).where("container_id = #{table_name}.id") }
                       }
                     ],
                     include: %i(project journals),
                     references: %i(projects),
                     date_column: "#{quoted_table_name}.created_at",
                     # sort by id so that limited eager loading doesn't break with postgresql
                     order_column: "#{table_name}.id"

  # makes virtual model WorkPackageHierarchy available
  has_closure_tree

  # Add on_destroy paper trail
  has_paper_trail

  ##################### WARNING #####################
  # Do not change the order of acts_as_attachable   #
  # and acts_as_journalized!                        #
  #                                                 #
  # This order ensures that no journal entries are  #
  # written after a project is destroyed.           #
  #                                                 #
  # See test/unit/project_test.rb                   #
  # test_destroying_root_projects_should_clear_data #
  # for details.                                    #
  ###################################################
  acts_as_attachable order: "#{Attachment.table_name}.file",
                     add_on_new_permission: :add_work_packages,
                     add_on_persisted_permission: %i[edit_work_packages add_work_package_attachments],
                     modification_blocked: ->(*) { readonly_status? },
                     extract_tsv: true

  associated_to_ask_before_destruction TimeEntry,
                                       ->(work_packages) {
                                         TimeEntry.on_work_packages(work_packages).any?
                                       },
                                       method(:cleanup_time_entries_before_destruction_of)

  include WorkPackage::Journalized
  prepend Journable::Timestamps

  historic_columns_from_current_record :identifier, :sequence_number

  def self.status_based_mode?
    Setting.work_package_done_ratio == "status"
  end

  def self.work_based_mode?
    Setting.work_package_done_ratio == "field"
  end

  def self.work_weighted_average_mode?
    Setting.total_percent_complete_mode == "work_weighted_average"
  end

  def self.simple_average_mode?
    Setting.total_percent_complete_mode == "simple_average"
  end

  def self.complete_on_status_closed?
    Setting.percent_complete_on_status_closed == "set_100p"
  end

  # Returns true if usr or current user is allowed to view the work_package
  def visible?(usr = User.current)
    usr.allowed_in_work_package?(:view_work_packages, self)
  end

  # RELATIONS
  def blockers
    # return work_packages that block me
    return WorkPackage.none if closed?

    blocking_relations = Relation.blocks.where(to_id: self)

    WorkPackage
      .where(id: blocking_relations.select(:from_id))
      .with_status_open
  end

  # Returns true if this work package is blocked by another work package that is still open
  def blocked?
    blockers.exists?
  end

  def to_s = to_fs

  # Human-readable label composed from the work package's type, id and subject.
  #
  # @param style [Symbol]
  #   :heading => "Bug #42: Fix login"
  #   :caption => "Bug: Fix login (#42)"
  # @return [String]
  def to_fs(style = :heading)
    case style
    when :heading then "#{type&.name} #{formatted_id}: #{subject}"
    when :caption then "#{"#{type.name}: " if type}#{subject} (#{formatted_id})"
    else raise ArgumentError, "unknown format style: #{style.inspect}"
    end
  end

  # Return true if the work_package is closed, otherwise false
  def closed?
    status.nil? || status.closed?
  end

  # Return true if the work_package's status is_readonly
  # Careful not to use +readonly?+ which is AR internals!
  def readonly_status?
    sent_status_report? || (status.present? && status.is_readonly?)
  end

  def status_report?
    type&.status_report? || false
  end

  def sent_status_report?
    status_report? && StatusReporting::Workflow.sent?(status)
  end

  def sent_status_report_in_database?
    return false if new_record?
    return sent_status_report? unless type_id_changed? || status_id_changed?

    type_before = type_id_changed? ? Type.find_by(id: type_id_in_database) : type
    return false unless type_before&.status_report?

    status_before = status_id_changed? ? Status.find_by(id: status_id_in_database) : status
    StatusReporting::Workflow.sent?(status_before)
  end

  # Returns true if the work_package is overdue
  def overdue?
    !due_date.nil? && (due_date < Time.zone.today) && !closed?
  end

  def milestone?
    type&.is_milestone?
  end

  alias_method :is_milestone?, :milestone?

  # The configuration to read from. A type carries has no config of its own: this work package stores
  # its type, and its project decides which of that type's variants applies
  def type_variant
    return type&.default_variant if project.nil?

    project.type_variant(type)
  end

  def included_in_totals_calculation?
    !status.excluded_from_totals
  end

  def done_ratio
    if WorkPackage.status_based_mode? && status&.default_done_ratio
      status.default_done_ratio
    else
      read_attribute(:done_ratio)
    end
  end

  def hide_attachments?
    project&.deactivate_work_package_attachments?
  end

  def estimated_hours=(hours)
    write_attribute :estimated_hours, convert_duration_to_hours(hours)
  end

  def remaining_hours=(hours)
    write_attribute :remaining_hours, convert_duration_to_hours(hours)
  end

  def done_ratio=(value)
    write_attribute :done_ratio, convert_value_to_percentage(value)
  end

  def set_derived_progress_hint(field_name, hint, **params)
    derived_progress_hints[field_name] = ProgressHint.new("#{field_name}.#{hint}", params)
  end

  def derived_progress_hint(field_name)
    derived_progress_hints[field_name]
  end

  def duration_in_hours
    duration * 24 if duration
  end

  def project_phase
    # This might look less efficient than using
    # ProjectPhase.find_by(definition_id: project_phase_definition_id, project_id: project_id)
    # as more phases are loaded.
    # However, the expected number of phases per project is rather small and this way, a project
    # loaded for multiple work packages can be reused.
    project&.phases&.detect { |phase| phase.definition_id == project_phase_definition_id }
  end

  # aliasing subject to name
  # using :alias is not possible as AR will add the subject method later
  def name
    subject
  end

  def status_id=(sid)
    self.status = nil
    write_attribute(:status_id, sid)
  end

  def priority_id=(pid)
    self.priority = nil
    write_attribute(:priority_id, pid)
  end

  def type_id=(tid)
    self.type = nil
    write_attribute(:type_id, tid)
  end

  # Overrides attributes= so that type_id gets assigned first
  def attributes=(new_attributes)
    return if new_attributes.nil?

    new_type_id = new_attributes["type_id"] || new_attributes[:type_id]
    if new_type_id
      self.type_id = new_type_id
    end

    super
  end

  # Set the done_ratio using the status if that setting is set.  This will keep the done_ratios
  # even if the user turns off the setting later
  def update_done_ratio_from_status
    if WorkPackage.status_based_mode? && status&.default_done_ratio
      self.done_ratio = status.default_done_ratio
    end
  end

  # check if user is allowed to edit WorkPackage Journals.
  # see Acts::Journalized::Permissions#journal_editable_by
  def journal_editable_by?(journal, user)
    if journal.internal?
      user.allowed_in_project?(:edit_others_internal_comments, project) ||
        (user.allowed_in_project?(:edit_own_internal_comments, project) && journal.user_id == user.id)
    else
      user.allowed_in_project?(:edit_work_package_comments, project) ||
        (user.allowed_in_work_package?(:edit_own_work_package_comments, self) && journal.user_id == user.id)
    end
  end

  # Returns a scope for the projects
  # the user is allowed to move a work package to
  def self.allowed_target_projects_on_move(user)
    Project.allowed_to(user, :move_work_packages)
  end

  def self.allowed_target_projects_on_copy(user)
    Project.allowed_to(user, :copy_work_packages)
  end

  # Returns a scope for the projects
  # the user is create a work package in
  def self.allowed_target_projects_on_create(user)
    Project.allowed_to(user, :add_work_packages)
  end

  # Extracted from the ReportsController.
  def self.by_type(project)
    count_and_group_by project:,
                       field: "type_id",
                       joins: ::Type.table_name
  end

  def self.by_version(project)
    # Counts via the target version associations rather than the deprecated
    # version_id column, so a work package assigned to several versions is
    # counted under each of them.
    sql = sanitize_sql_array(
      ["SELECT s.id AS status_id,
               COALESCE(s.category = 'closed', false) AS closed,
               wpv.version_id AS version_id,
               COUNT(i.id) AS total
          FROM #{WorkPackage.table_name} i
          INNER JOIN #{Status.table_name} s ON i.status_id = s.id
          INNER JOIN #{WorkPackageVersion.table_name} wpv
             ON wpv.work_package_id = i.id AND wpv.kind = :kind
         WHERE i.project_id = :project_id
         GROUP BY s.id, s.category, wpv.version_id",
       { kind: WorkPackageVersion.kinds[:target], project_id: project.id }]
    )
    ActiveRecord::Base.connection.select_all(sql).to_a
  end

  def self.by_priority(project)
    count_and_group_by project:,
                       field: "priority_id",
                       joins: IssuePriority.table_name
  end

  def self.by_category(project)
    sql = sanitize_sql_array(
      ["SELECT s.id AS status_id,
               COALESCE(s.category = 'closed', false) AS closed,
               wpc.category_id AS category_id,
               COUNT(i.id) AS total
          FROM #{WorkPackage.table_name} i
          INNER JOIN #{Status.table_name} s ON i.status_id = s.id
          INNER JOIN #{WorkPackageCategory.table_name} wpc ON wpc.work_package_id = i.id
         WHERE i.project_id = :project_id
         GROUP BY s.id, s.category, wpc.category_id",
       { project_id: project.id }]
    )
    ActiveRecord::Base.connection.select_all(sql).to_a
  end

  def self.by_assigned_to(project)
    count_and_group_by project:,
                       field: "assigned_to_id",
                       joins: User.table_name
  end

  def self.by_responsible(project)
    count_and_group_by project:,
                       field: "responsible_id",
                       joins: User.table_name
  end

  def self.by_author(project)
    count_and_group_by project:,
                       field: "author_id",
                       joins: User.table_name
  end

  def self.by_subproject(project)
    return unless project.descendants.active.any?

    ActiveRecord::Base.connection.select_all(
      "select    s.id as status_id,
        COALESCE(s.category = 'closed', false) as closed,
        i.project_id as project_id,
        count(i.id) as total
      from
        #{WorkPackage.table_name} i, #{Status.table_name} s
      where
        i.status_id=s.id
        and i.project_id IN (#{project.descendants.active.map(&:id).join(',')})
      group by s.id, s.category, i.project_id"
    ).to_a
  end

  def self.order_by_ancestors(direction)
    max_relation_depth = WorkPackageHierarchy
                         .group(:descendant_id)
                         .select(:descendant_id,
                                 "MAX(generations) AS depth")

    joins("LEFT OUTER JOIN (#{max_relation_depth.to_sql}) AS max_depth ON max_depth.descendant_id = work_packages.id")
      .reorder(Arel.sql("COALESCE(max_depth.depth, 0) #{direction}"))
      .select("#{table_name}.*, COALESCE(max_depth.depth, 0)")
  end

  # closure_tree 9.8 keeps its advisory lock until the outermost transaction commits.
  # In a savepoint, it releases the lock after each hierarchy change. Use this block for each
  # work package in a long transaction. If you do not, all work package creates, parent changes
  # and deletes wait until that transaction commits.
  # https://github.com/ClosureTree/closure_tree/commit/b4eb3df
  def self.with_hierarchy_savepoint(&)
    transaction(requires_new: true, &)
  end

  # Overrides Redmine::Acts::Customizable::ClassMethods#available_custom_fields
  def self.available_custom_fields(work_package)
    if work_package.project_id && work_package.type_id
      RequestStore.fetch(available_custom_field_key(work_package)) do
        available_custom_fields_from_db([work_package])
      end
    else
      []
    end
  end

  def self.clear_available_custom_fields_cache
    RequestStore.store.delete_if { |key, _| key.to_s.start_with?(AVAILABLE_CUSTOM_FIELDS_CACHE_PREFIX) }
  end

  def self.preload_available_custom_fields(work_packages)
    type_variant_ids = type_variant_ids_by_pair(work_packages)

    custom_fields = available_custom_fields_from_db(work_packages)
                    .select("array_agg(wp_variants.own_id) available_type_ids",
                            "custom_fields.*")
                    .group("custom_fields.id")

    work_packages.each do |work_package|
      type_variant_id = type_variant_ids[custom_field_pair(work_package)]

      RequestStore.store[available_custom_field_key(work_package)] =
        custom_fields.select { |cf| cf.available_type_ids.include?(type_variant_id) }
    end
  end

  # A work package stores its type, while its project may apply a variant resulting in a different
  # form configuration. The fields available therefore depend on the (project, type) pair
  # rather than the type alone.
  def self.type_variant_ids_by_pair(work_packages) # rubocop:disable Metrics/AbcSize
    pairs = work_packages.filter_map { |work_package| custom_field_pair(work_package) }.uniq
    return {} if pairs.empty?

    resolved = ProjectType
                 .where(project_id: pairs.map(&:first), type_id: pairs.map(&:last))
                 .pluck(:project_id, :type_id, :variant_id)
                 .to_h { |project_id, type_id, variant_id| [[project_id, type_id], variant_id] }

    # A pair with no row means the project does not use the type, so its base variant applies.
    base = TypeVariant.default_variant.where(type_id: pairs.map(&:last)).pluck(:type_id, :id).to_h
    pairs.index_with { |pair| resolved[pair] || base[pair.last] }
  end
  private_class_method :type_variant_ids_by_pair

  def self.custom_field_pair(work_package)
    return if work_package.project_id.nil? || work_package.type_id.nil?

    [work_package.project_id, work_package.type_id]
  end
  private_class_method :custom_field_pair

  def self.available_custom_fields_from_db(work_packages)
    # Drop unresolved pairs (e.g. stubbed types with no base variant in the DB): an empty
    # VALUES list is invalid SQL, and those work packages have no available custom fields.
    type_ids = type_variant_ids_by_pair(work_packages).values.compact.uniq
    return WorkPackageCustomField.none if type_ids.empty?

    WorkPackageCustomField
      .joins(form_configuration_custom_fields_join(type_ids))
      .distinct
  end
  private_class_method :available_custom_fields_from_db

  def self.custom_fields_activated_in(type_join, project_ids)
    WorkPackageCustomField
      .joins(type_join)
      .left_joins(:projects)
      .where(projects: { id: project_ids })
  end
  private_class_method :custom_fields_activated_in

  def self.custom_fields_for_all(type_join)
    WorkPackageCustomField
      .joins(type_join)
      .left_joins(:projects)
      .references(:projects)
      .where(is_for_all: true)
  end
  private_class_method :custom_fields_for_all

  # Match custom fields on the variant that owns the form configuration,
  # excluding fields that are hidden somewhere in the source
  def self.form_configuration_custom_fields_join(variant_ids)
    values = variant_ids.map { |id| "(#{id})" }.join(", ")
    driving_table = "JOIN (VALUES #{values}) AS wp_variants(own_id) ON TRUE"
    join, form_configuration_id, excluded = TypeVariant.form_configuration_join("wp_variants.own_id")
    exclusion = TypeVariant.excluded_custom_field_condition("custom_fields.id", excluded)

    "#{driving_table} #{join} " \
      "JOIN form_configuration_attributes fca " \
      "ON fca.custom_field_id = custom_fields.id AND fca.form_configuration_id = #{form_configuration_id} " \
      "AND fca.form_configuration_group_id IS NOT NULL AND #{exclusion}"
  end
  private_class_method :form_configuration_custom_fields_join

  def self.available_custom_field_key(work_package)
    :"#{AVAILABLE_CUSTOM_FIELDS_CACHE_PREFIX}#{work_package.project_id}_#{work_package.type_id}"
  end

  private_class_method :available_custom_field_key

  def custom_field_cache_key
    [project_id, type_id]
  end

  ##
  # Check whether the custom field is either required globally
  # or in the active type/variant form configuration
  def custom_field_required?(custom_field)
    super || required_custom_field_ids.include?(custom_field.id)
  end

  def required_custom_field_ids
    return [] unless project_id && type_id

    RequestStore.fetch(:"work_package_required_custom_fields_#{project_id}_#{type_id}") do
      type_variant&.required_custom_field_ids || []
    end
  end

  protected

  def <=>(other)
    other.id <=> id
  end

  private

  def default_custom_field_value(custom_field)
    custom_field.keep_usable_values(super, project)
  end

  def derived_progress_hints
    @derived_progress_hints ||= {}
  end

  def convert_duration_to_hours(value)
    if value.is_a?(String)
      begin
        value = DurationConverter.parse(value)
      rescue ChronicDuration::DurationParseError
        # keep invalid value, error shall be caught by numericality validator
      end
    end
    value
  end

  def convert_value_to_percentage(value)
    if value.is_a?(String) && PercentageConverter.valid?(value)
      value = PercentageConverter.parse(value)
    end
    value
  end

  # Default assignment based on category
  def default_assign
    if assigned_to.nil? && category&.assigned_to
      self.assigned_to = category.assigned_to
    end
  end

  # Closes duplicates if the work_package is being closed
  def close_duplicates
    return unless closing?

    duplicated_relations.includes(:from).map(&:from).each do |duplicate|
      # Reload is needed in case the duplicate was updated by a previous duplicate
      duplicate.reload
      # Don't re-close it if it's already closed
      next if duplicate.closed?

      # Close the duplicate
      close_duplicate(duplicate)
    end
  end

  def close_duplicate(duplicate)
    WorkPackages::UpdateService
      .new(user: User.system, model: duplicate, contract_class: EmptyContract)
      .call(status:, journal_cause: Journal::CausedByDuplicateWorkPackageClose.new(work_package: self))
      .on_failure { |res| Rails.logger.error "Failed to close duplicate ##{duplicate.id} of ##{id}: #{res.message}" }
  end

  # Query generator for selecting groups of issue counts for a project
  # based on specific criteria.
  # DANGER: :field and :joins MUST never come from user input, because
  # they are not SQL-escaped.
  #
  # Options
  # * project - Project to search in.
  # * field - String. Issue field to key off of in the grouping.
  # * joins - String. The table name to join against.
  def self.count_and_group_by(options)
    project = options.delete(:project)
    select_field = options.delete(:field)
    joins = options.delete(:joins)

    where = "i.#{select_field}=j.id"

    ActiveRecord::Base.connection.select_all(
      "SELECT s.id AS status_id,
        COALESCE(s.category = 'closed', false) AS closed,
        j.id AS #{select_field},
        count(i.id) AS total
      FROM
          #{WorkPackage.table_name} i, #{Status.table_name} s, #{joins} j
      WHERE
        i.status_id=s.id
        AND #{where}
        AND i.project_id=#{project.id}
      GROUP BY s.id, s.category, j.id"
    ).to_a
  end

  private_class_method :count_and_group_by

  def set_attachments_error_details
    if invalid_attachment = attachments.detect(&:invalid?)
      errors.messages[:attachments].first << " - #{invalid_attachment.errors.full_messages.first}"
    end
  end
end
