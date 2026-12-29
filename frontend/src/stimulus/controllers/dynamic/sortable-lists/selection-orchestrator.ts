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

import { BatchSelection, selectionKey, type SelectionAnchor } from 'core-common/batch-selection';
import { resolveItemId, resolveItemType } from './list-dom';
import {
  applyItemPresentation,
  applySelectionPresentation,
  itemIdentity,
  indexedActionIds,
  indexedFocusTarget,
  indexedListFor,
  indexedLists,
  listKeyOf,
  listBoundaryItem,
  liveOrderableKeys,
  liveOrderableListItems,
  neighborItem,
  orderedItemElements,
  orderedSelectedItemElements,
  resolveCandidate,
  resolveRangeItems,
  selectionOutdated,
  type SelectionCandidate,
} from './selection';
import { closestInteractiveElement } from 'core-common/interactive-element-helper';
import { isApplePlatform } from 'core-common/platform';
import { SelectionAnnouncements, type SelectionGesture } from 'core-common/selection-announcements';
import { clearSelectionOnEscape } from 'core-common/selection-escape';
import { isSelectAllShortcut } from 'core-common/selection-shortcuts';

/**
 * What the orchestrator needs from whatever hosts it.
 */
export interface SelectionHost {
  readonly rootElement:HTMLElement;
  readonly busy:boolean;
  readonly announcementScope:string;
  readonly descriptionId:string;
  selectionCountChanged?(count:number):void;
  // The consumer decides which element inside a row holds the tab stop.
  focusItem(itemElement:HTMLElement):void;
  // Must be the container moves use, so ranges and moves agree on what a
  // list's rows are.
  ownerRowsContainer(itemElement:HTMLElement):HTMLElement|null;
}

export type ActionScope =
  | { kind:'batch'; items:HTMLElement[] }
  | { kind:'indexed'; ids:string[]; items:[] }
  | { kind:'blocked'; items:[] }
  | { kind:'refused'; items:[] };

// What resolving an action scope does to the selection: nothing, replace it
// with the card alone only when the card is outside it, or replace it
// unconditionally.
type ScopeMutation = 'none'|'replace-if-unselected'|'replace';

/**
 * Batch selection: gestures in, model and presentation out.
 */
export class SelectionOrchestrator {
  private readonly selection = new BatchSelection();
  private navigation = 0;

  private readonly announcements = new SelectionAnnouncements(() => this.host.announcementScope);

  constructor(private readonly host:SelectionHost) {}

  get hasSelection():boolean {
    return this.selection.size > 0;
  }

  // The cards an action invoked from this card applies to, without touching
  // the selection: the batch when the card is a member, the card alone
  // otherwise. Consulted while a drag payload is built, before the batch is
  // frozen.
  actionScopeFor(itemElement:HTMLElement):ActionScope {
    return this.resolveActionScope(itemElement, 'none');
  }

  // Same, but an unselected orderable card becomes the selection first, so
  // a drag or a menu action on it leaves one consistent state behind.
  selectForAction(itemElement:HTMLElement):ActionScope {
    return this.resolveActionScope(itemElement, 'replace-if-unselected');
  }

  // A menu action relocates exactly this card, so a wider batch collapses
  // onto it rather than outliving the move. It must not manufacture a
  // selection where the user made none: a failed move would otherwise leave
  // that card selected.
  collapseForAction(itemElement:HTMLElement):ActionScope {
    return this.resolveActionScope(itemElement, this.hasSelection ? 'replace' : 'none');
  }

  private resolveActionScope(itemElement:HTMLElement, mutation:ScopeMutation):ActionScope {
    const candidate = resolveCandidate(this.host.rootElement, itemElement);
    if (!candidate?.orderable) {
      return { kind: 'refused', items: [] };
    }

    const key = { type: candidate.type, id: candidate.id };
    if (mutation === 'replace' || (mutation === 'replace-if-unselected' && !this.selection.has(key))) {
      this.selection.replace(key, candidate.listKey);
      // Painted now, not once the drag starts, so the page never shows a
      // batch the drag no longer contains. Speaks only when a wider batch
      // actually collapsed: selecting the card a gesture landed on is not a
      // loss the user needs read back.
      this.renderSelection('navigation');
    }

    if (!this.selection.has(key)) {
      return indexedListFor(itemElement)
        ? { kind: 'indexed', ids: [candidate.id], items: [] }
        : { kind: 'batch', items: [candidate.itemElement] };
    }

    const keys = this.selection.keys;
    if (keys.size > 1 && selectionOutdated(this.host.rootElement, keys)) return { kind: 'blocked', items: [] };

    const ids = indexedActionIds(this.host.rootElement, keys);
    if (ids) {
      return ids.length === keys.size ? { kind: 'indexed', ids, items: [] } : { kind: 'blocked', items: [] };
    }

    const items = orderedSelectedItemElements(this.host.rootElement, keys);
    if (items.length !== keys.size || items.some(indexedListFor)) return { kind: 'blocked', items: [] };

    return { kind: 'batch', items };
  }

  // Silent: the move announcement is the feedback, and "Selection cleared."
  // on top of it would be noise. Also drops an anchor a deselect left
  // behind, which a later Shift gesture would otherwise range from.
  clearSilently():void {
    if (this.selection.size === 0 && this.selection.anchor === null) {
      return;
    }

    this.selection.clear();
    this.syncSelectionPresentation();
    this.announcements.rebase(this.selection.keys);
  }

  // The platform's one multi-select modifier: ⌘ on Apple platforms, Ctrl
  // elsewhere. Meta is not an alternate modifier on Windows or Linux, and
  // Ctrl on Apple is the secondary click, never multi-select.
  private multiSelectModifier(event:MouseEvent|KeyboardEvent):boolean {
    return isApplePlatform() ? event.metaKey : event.ctrlKey;
  }

  readonly handleClick = (event:MouseEvent):void => {
    this.navigation += 1;
    // Ctrl-click is the secondary click on Apple platforms whatever else is
    // held, so it opens the contextual menu; Cmd is the multi-select key.
    if (event.ctrlKey && isApplePlatform()) {
      return;
    }

    const multiSelect = this.multiSelectModifier(event);
    const modified = event.shiftKey || multiSelect;
    const candidate = this.candidateForGesture(event.target);
    if (!candidate) {
      return;
    }

    if (!modified) {
      // Consumed before the busy check: falling through mid-move would open
      // the details pane on a card the batch was not allowed to follow.
      if (this.host.busy) {
        event.preventDefault();
        event.stopPropagation();
        return;
      }

      // A fixed card cannot join the batch, but must still clear the one
      // behind it.
      if (candidate.orderable) {
        this.selection.replace({ type: candidate.type, id: candidate.id }, candidate.listKey);
        this.renderSelection('navigation');
      } else {
        this.selection.clear();
        this.renderSelection('navigation');
      }
      return;
    }

    // Consumed regardless of `busy`: a modified gesture reaching the card's
    // own click handler would open the details pane on a selection toggle.
    event.preventDefault();
    event.stopPropagation();

    if (this.host.busy) {
      return;
    }

    if (!candidate.orderable) {
      this.announceSelection('not_selectable');
      return;
    }

    if (event.shiftKey) {
      this.extendSelectionTo(candidate);
    } else {
      this.toggleWithinCohort(candidate);
    }
  };

  // A link inside a card is a link first. The walk stops at the focus host
  // when the gesture landed inside it — the host may be focusable itself,
  // Backlogs cards carry tabindex — and at the item otherwise, which keeps
  // it bounded to the row for a host nested deeper than the item.
  private candidateForGesture(target:EventTarget|null):SelectionCandidate|null {
    const candidate = resolveCandidate(this.host.rootElement, target);
    if (!candidate) {
      return null;
    }

    if (!(target instanceof Element)) {
      return candidate;
    }

    // A menu rendered inside the card belongs to the menu, even where a
    // disabled item does not count as interactive.
    if (target.closest('[role="menu"]')) {
      return null;
    }

    const boundary = candidate.focusHost.contains(target) ? candidate.focusHost : candidate.itemElement;
    const interactive = closestInteractiveElement(target, boundary);

    return interactive ? null : candidate;
  }

  readonly handleKeydown = (event:KeyboardEvent):void => {
    const candidate = this.candidateForGesture(event.target);
    if (!candidate) {
      return;
    }

    switch (event.key) {
      case ' ':
        this.handleSpace(event, candidate);
        break;
      case 'ArrowDown':
      case 'ArrowUp':
        this.handleArrow(event, candidate, event.key === 'ArrowDown' ? 1 : -1);
        break;
      case 'Home':
      case 'End':
        this.handleBoundary(event, candidate, event.key === 'Home' ? 'first' : 'last');
        break;
      default:
        // Enter belongs to the card's own activation handler; Escape is
        // handled at the document.
        if (isSelectAllShortcut(event, isApplePlatform())) {
          this.handleSelectAll(event, candidate);
        }
        break;
    }
  };

  private handleSpace(event:KeyboardEvent, candidate:SelectionCandidate):void {
    event.preventDefault();

    // A held Space would otherwise toggle the card over and over.
    if (event.repeat) {
      return;
    }

    if (this.host.busy) {
      return;
    }

    if (!candidate.orderable) {
      this.announceSelection('not_selectable');
      return;
    }

    if (event.shiftKey) {
      this.extendSelectionTo(candidate);
    } else {
      this.toggleWithinCohort(candidate);
    }
  }

  private navigateIndexed(event:KeyboardEvent, candidate:SelectionCandidate, step:1|-1|'first'|'last'):boolean {
    const target = indexedFocusTarget(this.host.rootElement, candidate, step);
    if (!target) return false;

    const navigation = ++this.navigation;
    void target.then((element) => {
      if (element && navigation === this.navigation) this.focusAndMaybeExtend(event, element);
    });
    return true;
  }

  private handleArrow(event:KeyboardEvent, candidate:SelectionCandidate, offset:1|-1):void {
    event.preventDefault();

    if (this.navigateIndexed(event, candidate, offset)) return;

    const next = neighborItem(this.host.rootElement, candidate.itemElement, offset);
    if (!next) {
      return;
    }

    this.focusAndMaybeExtend(event, next);
  }

  // Consumed like an arrow, including in both no-op cases below.
  private handleBoundary(event:KeyboardEvent, candidate:SelectionCandidate, edge:'first'|'last'):void {
    event.preventDefault();

    if (this.navigateIndexed(event, candidate, edge)) return;

    const target = listBoundaryItem(this.host.rootElement, candidate.itemElement, edge);
    if (!target) {
      return;
    }

    // With Shift held the range still resizes out to the boundary.
    if (target === candidate.itemElement && !event.shiftKey) {
      return;
    }

    this.focusAndMaybeExtend(event, target);
  }

  // Focus moves even mid-move: only the range mutation waits for the host.
  private focusAndMaybeExtend(event:KeyboardEvent, target:HTMLElement):void {
    this.focusItemElement(target);

    if (!event.shiftKey || this.host.busy) {
      return;
    }

    const candidate = resolveCandidate(this.host.rootElement, target);
    if (!candidate) {
      return;
    }

    if (candidate.orderable) {
      this.extendSelectionTo(candidate);
    } else {
      this.announceSelection('not_selectable');
    }
  }

  private focusItemElement(target:HTMLElement):void {
    this.host.focusItem(target);
  }

  // Confined to the focused card's list, like a range.
  private handleSelectAll(event:KeyboardEvent, candidate:SelectionCandidate):void {
    const items = liveOrderableListItems(this.host.rootElement, candidate.itemElement)
      .filter((item) => item.type === candidate.type);
    // Only consumed once there is something to select: otherwise the
    // browser's own select-all still has to work.
    if (items.length === 0) {
      return;
    }

    event.preventDefault();

    if (this.host.busy) {
      return;
    }

    // A fixed focused card cannot anchor the batch, so the first orderable
    // card of the same list stands in.
    const anchor:SelectionAnchor = candidate.orderable
      ? { type: candidate.type, id: candidate.id, listKey: candidate.listKey }
      : { ...items[0], listKey: candidate.listKey };

    this.selection.selectAll(items, anchor);
    this.renderSelection('selection');
  }

  // At the document, in the bubble phase: focus routinely sits off the root
  // after a mouse selection, and an overlay's own Escape must run first.
  readonly handleEscape = (event:KeyboardEvent):void => {
    if (event.key === 'Escape') this.navigation += 1;
    // BatchSelection#toggle re-bases the anchor even on a deselect, so an
    // emptied selection can still leave one behind for Escape to drop.
    clearSelectionOnEscape(
      event,
      () => this.selection.size > 0 || this.selection.anchor !== null,
      () => {
        if (this.host.busy) return;

        this.selection.clear();
        this.renderSelection('selection');
      },
    );
  };

  // A batch holds one item type: "all of these together" has no meaning
  // across two kinds of thing, and a collection move sends one list of ids
  // to one endpoint.
  private cohortMatches(candidate:SelectionCandidate):boolean {
    const { anchor } = this.selection;

    return anchor === null || anchor.type === candidate.type;
  }

  // Every adding gesture routes through here, which is what keeps a mixed
  // batch unreachable.
  private toggleWithinCohort(candidate:SelectionCandidate):void {
    if (!this.cohortMatches(candidate)) {
      this.renderRangeRestart(candidate);
      return;
    }

    this.selection.toggle({ type: candidate.type, id: candidate.id }, candidate.listKey);
    this.renderSelection('selection');
  }

  private extendSelectionTo(candidate:SelectionCandidate):void {
    const { anchor } = this.selection;

    if (anchor && !this.cohortMatches(candidate)) {
      this.renderRangeRestart(candidate);
      return;
    }

    if (!anchor) {
      this.renderRangeRestart(candidate);
      return;
    }

    const range = resolveRangeItems(
      this.host.rootElement,
      anchor,
      candidate,
      this.host.ownerRowsContainer(candidate.itemElement),
    );

    if (range.ok) {
      this.selection.range(range.items);
      this.renderSelection('selection');
      return;
    }

    if (range.reason === 'crossList') {
      this.renderRangeRestart(candidate);
      return;
    }

    // Expanding the list can surface a truncated block, but never makes a
    // locked card orderable, so the two speak different messages.
    this.announceSelection(range.reason === 'locked' ? 'range_blocked' : 'range_unavailable');
  }

  // Always speaks, unlike renderSelection's count rule: a Shift gesture that
  // failed to form a range has no other feedback, even when the resulting
  // count is unchanged.
  private renderRangeRestart(candidate:SelectionCandidate):void {
    this.selection.replace({ type: candidate.type, id: candidate.id }, candidate.listKey);
    this.syncSelectionPresentation();
    this.announcements.rebase(this.selection.keys);
    this.announceSelection('range_restarted');
  }

  private renderSelection(kind:SelectionGesture, fullRepair = false):void {
    const previous = this.announcements.baseline;
    this.syncSelectionPresentation(fullRepair);
    this.announcements.commit(kind, this.selection.keys, previous);
  }

  paintItem(element:HTMLElement):void {
    const identity = itemIdentity(element);
    applyItemPresentation(element, identity !== null && this.selection.has(identity), this.host.descriptionId);
  }

  private syncSelectionPresentation(fullRepair = false):void {
    this.host.selectionCountChanged?.(this.selection.size);
    const current = this.selection.keys;
    const { baseline } = this.announcements;
    const changedKeys = fullRepair ? undefined : new Set([
      ...[...baseline].filter((key) => !current.has(key)),
      ...[...current].filter((key) => !baseline.has(key)),
    ]);

    applySelectionPresentation(this.host.rootElement, current, this.host.descriptionId, changedKeys);
  }

  private announceSelection(key:'selected'|'cleared'|'not_selectable'|'range_unavailable'|'range_blocked'|'range_restarted'):void {
    this.announcements.speak(key, this.selection.size);
  }

  // Repaints whether or not prune dropped anything: a morph can strip or
  // preserve the marker attribute independently of the model.
  reconcile():void {
    const root = this.host.rootElement;
    const live = liveOrderableKeys(root);
    const { anchor } = this.selection;
    const keys = new Set(this.selection.keys);
    if (anchor) keys.add(selectionKey(anchor));
    for (const { list, index } of indexedLists(root)) {
      for (const key of keys) {
        if (index.keys.has(key)) live.add(key);
      }
      if (anchor && index.keys.has(selectionKey(anchor))) this.selection.rebindAnchor(listKeyOf(list));
    }
    this.selection.prune(live);
    this.rebindAnchorList();
    this.renderSelection('selection', true);
  }

  // The anchor's list key is stamped when the anchor is set — drag *start*
  // for a drag — so a card dropped elsewhere still names its old list. Runs
  // after prune, so it only ever sees an anchor that still exists.
  private rebindAnchorList():void {
    const { anchor } = this.selection;
    if (!anchor) {
      return;
    }

    // Matched on type as well as id: ids collide across source tables.
    const element = orderedItemElements(this.host.rootElement)
      .find((item) => resolveItemId(item) === anchor.id && resolveItemType(item) === anchor.type);
    const candidate = element ? resolveCandidate(this.host.rootElement, element) : null;

    if (candidate) {
      this.selection.rebindAnchor(candidate.listKey);
    }
  }

  // Presentation only: a restored page brings its markup back under a fresh
  // orchestrator, whose model and render baseline are already empty.
  clearPresentation():void {
    this.host.selectionCountChanged?.(0);
    applySelectionPresentation(this.host.rootElement, new Set(), this.host.descriptionId);
  }

  teardown():void {
    this.navigation += 1;
    this.selection.clear();
    this.announcements.rebase(new Set());
    this.clearPresentation();
  }
}
