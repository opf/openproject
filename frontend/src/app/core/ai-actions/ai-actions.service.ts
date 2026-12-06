//-- copyright
// OpenProject is an open source project management software.
// Copyright (C) the OpenProject GmbH
//
// This program is free software; you can redistribute it and/or
// modify it under the terms of the GNU General Public License version 3.
//
// OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
// Copyright (C) 2006-2013 Jean-Philippe Lang
// Copyright (C) 2010-2013 the ChiliProject Team
//
// This program is free software; you can redistribute it and/or
// modify it under the terms of the GNU General Public License
// as published by the Free Software Foundation; either version 2
// of the License, or (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.
//
// See COPYRIGHT and LICENSE files for more details.
//++

import { inject, Injectable } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { firstValueFrom } from 'rxjs';
import { v4 as uuidv4 } from 'uuid';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { IHALCollection } from 'core-app/core/apiv3/types/hal-collection.type';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { TurboRequestsService } from 'core-app/core/turbo/turbo-requests.service';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import type { Marker, ModelRange } from '@ckeditor/ckeditor5-engine';
import type { ICKEditorInstance } from 'core-app/shared/components/editor/components/ckeditor/ckeditor.types';
import idFromLink from 'core-app/features/hal/helpers/id-from-link';
import isNewResource from 'core-app/features/hal/helpers/is-new-resource';

export interface IAiTextAction {
  id:number;
  label:string;
  position:number;
  injectsTypeTemplate:boolean;
  personal:boolean;
  group?:string;
}

export const INSTRUCTION_ENTRY_ID = 'instruction';
export const MANAGE_ENTRY_ID = 'manage';

export interface IAiPseudoEntry {
  id:typeof INSTRUCTION_ENTRY_ID|typeof MANAGE_ENTRY_ID;
  label:string;
  position:number;
  injectsTypeTemplate:false;
  personal:false;
  sticky:false;
}

export type IAiActionsEntry = IAiTextAction|IAiPseudoEntry;

type IAiTextActionCollection = IHALCollection<IAiTextAction> & { instructionsAllowed?:boolean };

interface ILinked {
  href?:string|null;
}

interface IEditorContextResource {
  id:string|null;
  _type?:string;
  // A changeset's projected resource carries the values chosen in the form, its $links stay the pristine ones.
  // https://community.openproject.org/wp/AA-245
  type?:unknown;
  project?:unknown;
  workPackage?:unknown;
  $links?:Record<string, unknown>;
}

export type IAiActionsEditor = Pick<ICKEditorInstance, 'getData'|'data'|'model'|'config'|'state'|'on'|'off'|'fire'>;

type IScope = 'document'|'selection';

interface IPendingRequest {
  requestId:string;
  editor:IAiActionsEditor;
  scope:IScope;
  stopWatching:() => void;
}

interface IRequestInput {
  scope:IScope;
  input:string;
}

type IDescriptionContext = { workPackageId:string }|{ projectId:string, typeId:string };

type IEditorContext = IDescriptionContext|{ comments:true, workPackageId:string };

interface IAcceptedDetail {
  requestId:string;
  text:string;
}

const FEATURE_FLAG = 'aiTextActions';
const LAST_ACTION_STORAGE_KEY = 'openproject.ai_actions.last_action_id';
const SELECTION_MARKER_PREFIX = 'ai-text-transform:selection:';
const START_REQUEST_ID = 'ai-text-transform-pane';
const COMMENT_FIELD = 'journal[notes]';
const ACTIVITY_TYPES = ['Activity', 'Activity::Comment'];
const COMMENTS_AREA = 'comments';
export const AI_TEXT_TRANSFORM_ACCEPTED_EVENT = 'op-dispatched:ai-text-transform:accepted';
export const AI_TEXT_TRANSFORM_CLOSED_EVENT = 'op-dispatched:ai-text-transform:closed';
export const AI_TEXT_TRANSFORM_APPLIED_EVENT = 'op:ai-text-transform:applied';
export const AI_TEXT_ACTIONS_CHANGED_EVENT = 'op-dispatched:ai-text-actions:changed';
const CONTEXT_CHANGED_EVENT = 'op:ai-actions:context-changed';

/**
 * Counterpart of the CKEditor Assistant button, which only renders the list and reports the chosen
 * action. Availability is decided server-side; an empty list keeps the button hidden.
 */
@Injectable({ providedIn: 'root' })
export class AiActionsService {
  private http = inject(HttpClient);

  private pathHelper = inject(PathHelperService);

  private configuration = inject(ConfigurationService);

  private turboRequests = inject(TurboRequestsService);

  private toast = inject(ToastService);

  private I18n = inject(I18nService);

  // The page shows one result pane at a time, so only the request behind it can be applied.
  private pending:IPendingRequest|null = null;

  private latestRequestId:string|null = null;

  private editors = new Set<IAiActionsEditor>();

  // A refresh resets the list to the editor's configured resource unless it sends the resource of the last change.
  private lastResources = new WeakMap<IAiActionsEditor, IEditorContextResource>();

  constructor() {
    document.addEventListener(AI_TEXT_TRANSFORM_ACCEPTED_EVENT, (event) => {
      this.apply((event as CustomEvent<IAcceptedDetail>).detail);
    });
    document.addEventListener(AI_TEXT_TRANSFORM_CLOSED_EVENT, (event) => {
      this.forget((event as CustomEvent<{ requestId:string }>).detail.requestId);
    });
    document.addEventListener(AI_TEXT_ACTIONS_CHANGED_EVENT, () => this.refreshActions());
  }

  register(editor:IAiActionsEditor):void {
    this.editors.add(editor);
    editor.on(CONTEXT_CHANGED_EVENT, (_event, data?:{ resource?:IEditorContextResource }) => {
      if (data?.resource) {
        this.lastResources.set(editor, data.resource);
      }
    });
    editor.on('destroy', () => this.editors.delete(editor));
  }

  refreshActions():void {
    this.editors.forEach((editor) => {
      if (editor.state === 'destroyed') {
        this.editors.delete(editor);
        return;
      }

      const resource = this.lastResources.get(editor);
      editor.fire(CONTEXT_CHANGED_EVENT, resource ? { resource } : undefined);
    });
  }

  async actionsFor(resource:IEditorContextResource|undefined, field:string|undefined):Promise<IAiActionsEntry[]> {
    if (!this.configuration.activeFeatureFlags.includes(FEATURE_FLAG)) {
      return [];
    }

    const path = this.listPath(resource, field);

    if (path === null) {
      return [];
    }

    try {
      const collection = await firstValueFrom(this.http.get<IAiTextActionCollection>(path));
      const actions = this.grouped(collection._embedded.elements
        .map(({ id, label, position, injectsTypeTemplate, personal }) => ({
          id, label, position, injectsTypeTemplate, personal: personal === true,
        }))
        .sort((a, b) => Number(b.personal) - Number(a.personal) || a.position - b.position));

      if (!collection.instructionsAllowed) {
        return actions;
      }

      return [
        this.pseudoEntry(INSTRUCTION_ENTRY_ID, 'js.editor.ai_actions.write_instruction'),
        ...actions,
        this.pseudoEntry(MANAGE_ENTRY_ID, 'js.editor.ai_actions.manage'),
      ];
    } catch {
      return [];
    }
  }

  contextKey(resource:IEditorContextResource|undefined, field:string|undefined):string|null {
    return this.listPath(resource, field);
  }

  contextSnapshot(resource:IEditorContextResource):IEditorContextResource {
    const { id, _type, type, project, $links } = resource;

    return { id, _type, type, project, $links };
  }

  defaultAction(actions:IAiActionsEntry[]):IAiActionsEntry|undefined {
    const lastActionId = this.lastActionId();

    const actionsToShow = actions.filter((action) => !this.isPseudoEntry(action));

    return actionsToShow.find((action) => String(action.id) === lastActionId) ?? actionsToShow[0] ?? actions[0];
  }

  async run(action:IAiActionsEntry, editor:IAiActionsEditor, resource?:IEditorContextResource):Promise<void> {
    if (action.id === MANAGE_ENTRY_ID) {
      window.open(this.pathHelper.myTextActionsPath(), '_blank', 'noopener');
      return;
    }

    const instruction = action.id === INSTRUCTION_ENTRY_ID;
    if (!instruction) {
      this.rememberAction(action);
    }

    const requestId = uuidv4();
    this.latestRequestId = requestId;
    // An action that injects the type template rewrites the whole description.
    const { scope, input } = (action.injectsTypeTemplate ? null : this.markSelection(editor, requestId))
      ?? { scope: 'document', input: editor.getData() };

    const body = new FormData();
    Object.entries({
      request_id: requestId,
      ...(instruction ? {} : { action_id: String(action.id) }),
      scope,
      input,
      ...this.paneContext(resource, editor.config.get('openProject.context.field') as string|undefined),
    }).forEach(([name, value]) => body.set(name, value));

    try {
      // Starting another action aborts this request, so an older pane cannot answer last and cover the newer one.
      await this.turboRequests.request(
        instruction ? this.pathHelper.aiTextTransformPanesComposePath() : this.pathHelper.aiTextTransformPanesPath(),
        { method: 'POST', body, headers: { Accept: 'text/vnd.turbo-stream.html' }, credentials: 'same-origin' },
        true,
        START_REQUEST_ID,
      );
    } catch (error) {
      this.removeMarker(editor, requestId);
      if (!(error instanceof DOMException && error.name === 'AbortError')) {
        this.toast.addError(this.I18n.t('js.editor.ai_actions.start_failed'));
      }
      return;
    }

    if (this.latestRequestId !== requestId) {
      this.removeMarker(editor, requestId);
      return;
    }

    if (this.pending) {
      this.forget(this.pending.requestId);
    }
    this.pending = { requestId, editor, scope, stopWatching: this.watch(requestId, editor) };
  }

  // The accepted event arrives through a turbo stream, so only requests started here may write into an editor.
  // A destroyed editor gets no answer, so the pane tells the user it is gone.
  private apply({ requestId, text }:IAcceptedDetail):void {
    const request = this.pending;
    if (request?.requestId !== requestId) {
      return;
    }

    // The marker holds the range to replace, so it is removed only below.
    request.stopWatching();
    this.pending = null;
    if (request.editor.state === 'destroyed') {
      return;
    }

    const { model, data } = request.editor;
    const marker = model.markers.get(this.markerName(requestId));
    const range = request.scope === 'document'
      ? model.createRangeIn(model.document.getRoot()!)
      : this.markedRange(request.editor, marker);
    const ok = range !== null;

    model.change((writer) => {
      if (range) {
        model.insertContent(data.parse(text), range);
      }
      if (marker) {
        writer.removeMarker(marker);
      }
    });

    window.dispatchEvent(new CustomEvent(AI_TEXT_TRANSFORM_APPLIED_EVENT, { detail: { requestId, ok } }));
  }

  private forget(requestId:string):void {
    if (this.pending?.requestId === requestId) {
      this.pending.stopWatching();
      if (this.pending.scope === 'selection') {
        this.removeMarker(this.pending.editor, requestId);
      }
      this.pending = null;
    }
  }

  // The marker follows edits elsewhere while the run streams. A selection of several ranges, such as
  // table cells, cannot be replaced as one range, so it runs on the whole document.
  private markSelection(editor:IAiActionsEditor, requestId:string):IRequestInput|null {
    const { model, data } = editor;
    const { selection } = model.document;
    const range = selection.getFirstRange();
    if (selection.isCollapsed || selection.rangeCount !== 1 || !range) {
      return null;
    }

    const markdown = data.stringify(model.getSelectedContent(selection));
    if (markdown.trim() === '') {
      return null;
    }

    model.change((writer) => {
      writer.addMarker(this.markerName(requestId), { range, usingOperation: false });
    });

    return { scope: 'selection', input: markdown };
  }

  // Deleting the marked text moves the marker into the graveyard, or collapses it when blocks merge.
  private markedRange(editor:IAiActionsEditor, marker:Marker|null):ModelRange|null {
    const range = marker?.getRange();
    if (!range || range.isCollapsed || range.root === editor.model.document.graveyard) {
      return null;
    }

    return range;
  }

  private removeMarker(editor:IAiActionsEditor, requestId:string):void {
    const marker = editor.state === 'destroyed' ? null : editor.model.markers.get(this.markerName(requestId));
    if (marker) {
      editor.model.change((writer) => writer.removeMarker(marker));
    }
  }

  private markerName(requestId:string):string {
    return `${SELECTION_MARKER_PREFIX}${requestId}`;
  }

  // Replacing the whole content (a reset comment draft, quoting) or switching to the source mode, whose
  // CodeMirror value wins over the model, leaves no editor text the result could replace.
  private watch(requestId:string, editor:IAiActionsEditor):() => void {
    const forget = () => this.forget(requestId);
    editor.data.on('set', forget);
    editor.on('op:source-code-enabled', forget);

    return () => {
      editor.data.off('set', forget);
      editor.off('op:source-code-enabled', forget);
    };
  }

  private paneContext(resource:IEditorContextResource|undefined, field:string|undefined):Record<string, string> {
    const context = this.editorContext(resource, field);
    if (!context) {
      return {};
    }
    if ('comments' in context) {
      return { work_package_id: context.workPackageId, area: COMMENTS_AREA };
    }

    return 'workPackageId' in context
      ? { work_package_id: context.workPackageId }
      : { project_id: context.projectId, type_id: context.typeId };
  }

  private pseudoEntry(id:IAiPseudoEntry['id'], labelKey:string):IAiPseudoEntry {
    return {
      id,
      label: this.I18n.t(labelKey),
      position: 0,
      injectsTypeTemplate: false,
      personal: false,
      sticky: false,
    };
  }

  private isPseudoEntry(action:IAiActionsEntry):action is IAiPseudoEntry {
    return action.id === INSTRUCTION_ENTRY_ID || action.id === MANAGE_ENTRY_ID;
  }

  // Headings only help to tell the user's own actions from the shared ones.
  private grouped(actions:IAiTextAction[]):IAiTextAction[] {
    if (!actions.some((action) => action.personal)) {
      return actions;
    }

    const personal = this.I18n.t('js.editor.ai_actions.group_personal');
    const instance = this.I18n.t('js.editor.ai_actions.group_instance');
    return actions.map((action) => ({ ...action, group: action.personal ? personal : instance }));
  }

  private rememberAction(action:IAiActionsEntry):void {
    this.withStorage((storage) => storage.setItem(LAST_ACTION_STORAGE_KEY, String(action.id)));
  }

  private lastActionId():string|null {
    return this.withStorage((storage) => storage.getItem(LAST_ACTION_STORAGE_KEY));
  }

  private withStorage<T>(access:(storage:Storage) => T):T|null {
    try {
      return access(window.localStorage);
    } catch {
      return null;
    }
  }

  private listPath(resource:IEditorContextResource|undefined, field:string|undefined):string|null {
    const paths = this.pathHelper.api.v3;
    const context = this.editorContext(resource, field);

    if (context === undefined) {
      return paths.aiTextActions();
    }
    if (context === null) {
      return null;
    }
    if ('comments' in context) {
      return paths.aiTextActionsByWorkPackage(context.workPackageId, COMMENTS_AREA);
    }

    return 'workPackageId' in context
      ? paths.aiTextActionsByWorkPackage(context.workPackageId)
      : paths.aiTextActionsByProject(context.projectId, context.typeId);
  }

  // undefined for the editors that are neither a work package description nor its comments,
  // null for a new work package without project or type.
  private editorContext(
    resource:IEditorContextResource|undefined,
    field:string|undefined,
  ):IEditorContext|null|undefined {
    if (resource?._type === 'WorkPackage' && field === 'description') {
      return this.descriptionContext(resource);
    }

    const workPackageId = resource && ACTIVITY_TYPES.includes(resource._type ?? '') && field === COMMENT_FIELD
      ? this.linkedId(resource, 'workPackage')
      : null;

    return workPackageId ? { comments: true, workPackageId } : undefined;
  }

  private descriptionContext(resource:IEditorContextResource):IDescriptionContext|null {
    if (!isNewResource(resource)) {
      return { workPackageId: resource.id! };
    }

    const projectId = this.linkedId(resource, 'project');
    const typeId = this.linkedId(resource, 'type');

    return projectId && typeId ? { projectId, typeId } : null;
  }

  private linkedId(resource:IEditorContextResource, name:'project'|'type'|'workPackage'):string|null {
    const value = resource[name] as ILinked|null|undefined;
    const href = value === undefined ? (resource.$links?.[name] as ILinked|undefined)?.href : value?.href;

    return href ? idFromLink(href) : null;
  }
}
