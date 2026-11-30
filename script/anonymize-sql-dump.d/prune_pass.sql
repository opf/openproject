CREATE FUNCTION pg_temp.prune_pass() RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE total bigint := 0;
BEGIN
  total := total + pg_temp.prune_everywhere('project_id', 'projects', skip => ARRAY['gitlab_pipelines']);
  total := total + pg_temp.prune('projects', 'parent_id', 'projects');
  total := total + pg_temp.prune('projects', 'template_id', 'projects', true);
  total := total + pg_temp.prune('subproject_template_assignments', 'template_id', 'projects');

  total := total + pg_temp.prune_everywhere('work_package_id', 'work_packages',
                                            nullify_in => ARRAY['meeting_agenda_items', 'meeting_outcomes']);
  total := total + pg_temp.prune('work_packages', 'parent_id', 'work_packages', true);
  total := total + pg_temp.prune('work_packages', 'version_id', 'versions', true);
  total := total + pg_temp.prune('work_packages', 'category_id', 'categories', true);
  total := total + pg_temp.prune('work_packages', 'budget_id', 'budgets', true);
  total := total + pg_temp.prune('work_packages', 'sprint_id', 'sprints', true);
  total := total + pg_temp.prune('work_packages', 'backlog_bucket_id', 'backlog_buckets', true);
  total := total + pg_temp.prune('work_package_journals', 'sprint_id', 'sprints', true);
  total := total + pg_temp.prune('work_package_journals', 'backlog_bucket_id', 'backlog_buckets', true);
  total := total + pg_temp.prune('work_package_hierarchies', 'ancestor_id', 'work_packages');
  total := total + pg_temp.prune('work_package_hierarchies', 'descendant_id', 'work_packages');
  total := total + pg_temp.prune('relations', 'from_id', 'work_packages');
  total := total + pg_temp.prune('relations', 'to_id', 'work_packages');
  total := total + pg_temp.prune('work_package_versions', 'version_id', 'versions');
  total := total + pg_temp.prune('version_settings', 'version_id', 'versions');
  total := total + pg_temp.prune('work_package_categories', 'category_id', 'categories');
  total := total + pg_temp.prune('time_entries', 'rate_id', 'rates', true);
  total := total + pg_temp.prune('cost_entries', 'rate_id', 'rates', true);
  total := total + pg_temp.prune('time_entry_activities_projects', 'activity_id', 'enumerations');

  total := total + pg_temp.prune('wiki_pages', 'wiki_id', 'wikis');
  total := total + pg_temp.prune('wiki_pages', 'parent_id', 'wiki_pages', true);
  total := total + pg_temp.prune('wiki_redirects', 'wiki_id', 'wikis');
  total := total + pg_temp.prune('menu_items', 'navigatable_id', 'wikis');
  total := total + pg_temp.prune('menu_items', 'parent_id', 'menu_items');

  total := total + pg_temp.prune('messages', 'forum_id', 'forums');
  total := total + pg_temp.prune('messages', 'parent_id', 'messages');
  total := total + pg_temp.prune('messages', 'last_reply_id', 'messages', true);
  total := total + pg_temp.prune('message_work_packages', 'message_id', 'messages');
  total := total + pg_temp.prune('forums', 'last_message_id', 'messages', true);

  total := total + pg_temp.prune('meetings', 'recurring_meeting_id', 'recurring_meetings', true);
  total := total + pg_temp.prune('recurring_meeting_historic_schedules', 'recurring_meeting_id', 'recurring_meetings');
  total := total + pg_temp.prune('recurring_meeting_interim_responses', 'recurring_meeting_id', 'recurring_meetings');
  total := total + pg_temp.prune('scheduled_meetings', 'recurring_meeting_id', 'recurring_meetings');
  total := total + pg_temp.prune('scheduled_meetings', 'meeting_id', 'meetings');
  total := total + pg_temp.prune('meeting_sections', 'meeting_id', 'meetings');
  total := total + pg_temp.prune('meeting_agenda_items', 'meeting_id', 'meetings');
  total := total + pg_temp.prune('meeting_participants', 'meeting_id', 'meetings');
  total := total + pg_temp.prune('meeting_agenda_items', 'meeting_section_id', 'meeting_sections');
  total := total + pg_temp.prune('meeting_outcomes', 'meeting_agenda_item_id', 'meeting_agenda_items');

  total := total + pg_temp.prune('member_roles', 'member_id', 'members');
  total := total + pg_temp.prune('labor_budget_items', 'budget_id', 'budgets');
  total := total + pg_temp.prune('material_budget_items', 'budget_id', 'budgets');
  total := total + pg_temp.prune('grid_widgets', 'grid_id', 'grids');
  total := total + pg_temp.prune('views', 'query_id', 'queries');
  total := total + pg_temp.prune('export_settings', 'query_id', 'queries');
  total := total + pg_temp.prune('ical_token_query_assignments', 'query_id', 'queries');
  total := total + pg_temp.prune('ordered_work_packages', 'query_id', 'queries');
  total := total + pg_temp.prune('ordered_persisted_query_entities', 'persisted_query_id', 'persisted_queries');
  total := total + pg_temp.prune('persisted_views', 'parent_id', 'persisted_views');
  total := total + pg_temp.prune('sprint_goals', 'sprint_id', 'sprints');
  total := total + pg_temp.prune('changesets', 'repository_id', 'repositories');
  total := total + pg_temp.prune('changes', 'changeset_id', 'changesets');
  total := total + pg_temp.prune('changesets_work_packages', 'changeset_id', 'changesets');
  total := total + pg_temp.prune('issue_form_fields', 'issue_form_id', 'issue_forms');
  total := total + pg_temp.prune_unlinked('form_configurations', 'type_variants', 'form_configuration_id', 'r.is_default');
  total := total + pg_temp.prune('form_configuration_groups', 'form_configuration_id', 'form_configurations');
  total := total + pg_temp.prune('form_configuration_groups', 'query_id', 'queries');
  total := total + pg_temp.prune_unlinked('queries', 'form_configuration_groups', 'query_id',
                                          'NOT EXISTS (SELECT FROM form_group_queries o WHERE o.id = r.id)');
  total := total + pg_temp.prune('form_configuration_attributes', 'form_configuration_id', 'form_configurations');
  total := total + pg_temp.prune('form_configuration_attributes', 'form_configuration_group_id', 'form_configuration_groups');
  total := total + pg_temp.prune_unlinked('workflows', 'type_variants', 'workflow_id');
  total := total + pg_temp.prune('workflows_status_transitions', 'workflow_id', 'workflows');
  total := total + pg_temp.prune('workflows', 'type_variant_id', 'type_variants');
  total := total + pg_temp.prune('custom_fields_types', 'type_variant_id', 'type_variants');
  total := total + pg_temp.prune('project_custom_field_type_mappings', 'type_variant_id', 'type_variants');
  total := total + pg_temp.prune('custom_field_project_specific_value_restrictions', 'custom_option_id', 'custom_options');
  total := total + pg_temp.prune('custom_field_project_specific_value_restrictions', 'hierarchy_item_id', 'hierarchical_items');
  total := total + pg_temp.prune('project_types', 'variant_id', 'type_variants');
  total := total + pg_temp.prune('bcf_viewpoints', 'issue_id', 'bcf_issues');
  total := total + pg_temp.prune('bcf_comments', 'issue_id', 'bcf_issues');
  total := total + pg_temp.prune('bcf_comments', 'viewpoint_id', 'bcf_viewpoints', true);
  total := total + pg_temp.prune('reminder_notifications', 'reminder_id', 'reminders');
  total := total + pg_temp.prune('reminder_notifications', 'notification_id', 'notifications');
  total := total + pg_temp.prune('resource_allocation_scheduled_entries', 'resource_allocation_id', 'resource_allocations');
  total := total + pg_temp.prune_unlinked('automations', 'automations_projects', 'automation_id',
                                          'NOT EXISTS (SELECT FROM project_limited_automations o WHERE o.id = r.id)');
  total := total + pg_temp.prune_everywhere('automation_id', 'automations');

  total := total + pg_temp.prune_unlinked('github_pull_requests', 'github_pull_requests_work_packages', 'github_pull_request_id');
  total := total + pg_temp.prune('github_check_runs', 'github_pull_request_id', 'github_pull_requests');
  total := total + pg_temp.prune('deploy_status_checks', 'github_pull_request_id', 'github_pull_requests');
  total := total + pg_temp.prune_unlinked('gitlab_merge_requests', 'gitlab_merge_requests_work_packages', 'gitlab_merge_request_id');
  total := total + pg_temp.prune('gitlab_pipelines', 'gitlab_merge_request_id', 'gitlab_merge_requests');
  total := total + pg_temp.prune_unlinked('gitlab_issues', 'gitlab_issues_work_packages', 'gitlab_issue_id');
  total := total + pg_temp.prune_unlinked('gitlab_commits', 'gitlab_commits_work_packages', 'gitlab_commit_id');

  total := total + pg_temp.prune_polymorphic('attachments', 'container');
  total := total + pg_temp.prune_polymorphic('comments', 'commented');
  total := total + pg_temp.prune_polymorphic('custom_values', 'customized');
  total := total + pg_temp.prune_polymorphic('custom_comments', 'customized');
  total := total + pg_temp.prune_polymorphic('calculated_value_errors', 'customized');
  total := total + pg_temp.prune_polymorphic('watchers', 'watchable');
  total := total + pg_temp.prune_polymorphic('emoji_reactions', 'reactable');
  total := total + pg_temp.prune_polymorphic('favorites', 'favorited');
  total := total + pg_temp.prune_polymorphic('notifications', 'resource');
  total := total + pg_temp.prune_polymorphic('reminders', 'remindable');
  total := total + pg_temp.prune_polymorphic('members', 'entity');
  total := total + pg_temp.prune_polymorphic('time_entries', 'entity');
  total := total + pg_temp.prune_polymorphic('cost_entries', 'entity');
  total := total + pg_temp.prune_polymorphic('resource_allocations', 'entity');
  total := total + pg_temp.prune_polymorphic('grids', 'linked');
  total := total + pg_temp.prune_polymorphic('friendly_id_slugs', 'sluggable');
  total := total + pg_temp.prune_polymorphic('wiki_page_links', 'linkable');
  total := total + pg_temp.prune_polymorphic('labelings', 'labelable');
  total := total + pg_temp.prune_unreferenced_labels();
  total := total + pg_temp.prune_polymorphic('ordered_persisted_query_entities', 'entity');
  total := total + pg_temp.prune_polymorphic('persisted_views', 'query');
  total := total + pg_temp.prune_polymorphic('journals', 'journable');

  total := total + pg_temp.prune_everywhere('journal_id', 'journals', with_journal_tables => true);
  total := total + pg_temp.prune_journal_data();
  RETURN total;
END $$;
