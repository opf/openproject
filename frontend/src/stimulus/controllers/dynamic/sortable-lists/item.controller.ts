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

import {
  attachClosestEdge,
  type Edge,
  extractClosestEdge,
} from '@atlaskit/pragmatic-drag-and-drop-hitbox/closest-edge';
import { combine } from '@atlaskit/pragmatic-drag-and-drop/combine';
import { draggable, dropTargetForElements } from '@atlaskit/pragmatic-drag-and-drop/element/adapter';
import { formatURLsForExternal } from '@atlaskit/pragmatic-drag-and-drop/element/format-urls-for-external';
import { preserveOffsetOnSource } from '@atlaskit/pragmatic-drag-and-drop/element/preserve-offset-on-source';
import { setCustomNativeDragPreview } from '@atlaskit/pragmatic-drag-and-drop/element/set-custom-native-drag-preview';
import { preventUnhandled } from '@atlaskit/pragmatic-drag-and-drop/prevent-unhandled';
import { type Input } from '@atlaskit/pragmatic-drag-and-drop/types';
import { Controller, type ActionEvent } from '@hotwired/stimulus';
import type { ActionMenuElement } from '@openproject/primer-view-components/app/components/primer/alpha/action_menu/action_menu_element';
import { suspendDraggableWhileEditing } from 'core-common/drag-and-drop/suspend-draggable-while-editing';
import { platformBadgesMultiUrlDrags } from 'core-common/platform';
import { closestDragBlockingElement } from 'core-stimulus/helpers/interactive-element-helper';
import {
  clearDragSource,
  isDragSource,
  markDragSource,
  permittedDestinationsAllowDrop,
  isItemFromRoot,
  sortableDragSourceData,
  sortableItemIdentity,
  type RegisteredRootAwareChild,
  type SortableDragSourceData,
  type SortableListsRoot,
} from './drag-and-drop';
import {
  dragDisabledByRoot,
  isMoveDirection,
  isOrderableItem,
  itemMobility,
  resolveItemExternalUrl,
  resolveItemLabel,
  sortableItemSelector,
  sortableLockedAttribute,
  sortableScopeCountAttribute,
  type DestinationIdentity,
} from './list-dom';
import { webLinkHref } from './external-data';
import { primaryMenuOf } from './menu-dom';
import { renderDragPreview } from './preview';

type CleanupFn = () => void;

// The server marks a move item locked when it renders it disabled for a
// reason direction gating cannot see, such as a scope above the batch cap.
const isLocked = (item:HTMLElement):boolean => item.hasAttribute(sortableLockedAttribute);

export default class ItemController extends Controller<HTMLElement> implements RegisteredRootAwareChild {
  static targets = ['handle', 'preview', 'moveItem', 'moveMenu', 'moveDivider', 'moveUnavailable', 'focus'];
  static elements = { menu: 'action-menu' };

  static values = {
    id: String,
    type: String,
    externalUrl: String,
    hideUnavailable: { type: Boolean, default: true },
    // See ItemMobility in list-dom. A `confined` item is still a full drag
    // source; only the lists the batch's permitted set names accept it.
    mobility: { type: String, default: 'free' },
  };

  declare readonly idValue:string;
  declare readonly hasIdValue:boolean;
  declare readonly typeValue:string;
  declare readonly hasTypeValue:boolean;
  declare readonly externalUrlValue:string;
  declare readonly hasExternalUrlValue:boolean;
  declare readonly hideUnavailableValue:boolean;

  declare readonly handleTarget:HTMLElement;
  declare readonly hasHandleTarget:boolean;
  declare readonly previewTarget:HTMLElement;
  declare readonly hasPreviewTarget:boolean;
  declare readonly moveItemTargets:HTMLElement[];
  declare readonly moveMenuTarget:HTMLElement;
  declare readonly hasMoveMenuTarget:boolean;
  declare readonly moveDividerTarget:HTMLElement;
  declare readonly moveUnavailableTargets:HTMLElement[];
  declare readonly hasMoveDividerTarget:boolean;
  declare readonly focusTarget:HTMLElement;
  declare readonly hasFocusTarget:boolean;

  // Provided by the stimulus-elements blessing; absent when the item is not
  // inside a Primer action-menu (a drag-only consumer), in which case the move
  // menu simply does nothing — drag behavior is unaffected.
  declare readonly menuElement:ActionMenuElement;
  declare readonly hasMenuElement:boolean;

  private cleanupFn?:CleanupFn;
  private dropIndicatorElement?:HTMLElement;
  private root?:SortableListsRoot;
  private moveRefreshScheduled = false;
  private handleSyncScheduled = false;
  private registeredHandle:HTMLElement|null = null;
  // URLs this drag handed the platform; Pragmatic builds the external payload
  // before the preview.
  private externalUrlCount = 0;

  private readonly onMenuToggle = (event:Event):void => {
    // An optimistic in-list drag leaves the server-rendered direction
    // availability stale, so it is recomputed when the card's own menu opens.
    // The toggle event does not bubble, so listen in capture phase, and only
    // for the menu's primary overlay. Read newState by duck typing rather than
    // `instanceof ToggleEvent` so a browser without the ToggleEvent global
    // cannot throw.
    if ('newState' in event && event.newState === 'open'
      && this.hasMenuElement
      && primaryMenuOf(event.target) === this.menuElement) {
      this.refreshMoveMenuAvailability();
    }
  };

  connect():void {
    this.warnOnMissingValues();
    this.register();
    this.element.addEventListener('toggle', this.onMenuToggle, true);
  }

  disconnect():void {
    // A morph can remove a hovering row mid-drag; without this the drop indicator
    // it owns on a sibling row is never cleared (no onDrop fires, and no other
    // controller may clear a foreign owner), leaving a phantom drop line.
    this.clearDropIndicator();
    this.cleanupFn?.();
    this.cleanupFn = undefined;
    this.element.removeEventListener('toggle', this.onMenuToggle, true);
    this.disconnectRoot();
  }

  // Gates move items that arrive in a deferred menu fragment, after the
  // open toggle has already refreshed availability. The callback fires for
  // every item of the fragment, so the refresh waits for the last one.
  moveItemTargetConnected():void {
    if (this.moveRefreshScheduled) {
      return;
    }

    this.moveRefreshScheduled = true;
    queueMicrotask(() => {
      this.moveRefreshScheduled = false;
      this.refreshMoveMenuAvailability();
    });
  }

  // Pragmatic binds the handle element at registration, so a handle that a
  // stream render replaced without a morph would no longer start a drag.
  handleTargetConnected():void {
    this.scheduleHandleSync();
  }

  handleTargetDisconnected():void {
    this.scheduleHandleSync();
  }

  private scheduleHandleSync():void {
    if (this.handleSyncScheduled) {
      return;
    }

    this.handleSyncScheduled = true;
    queueMicrotask(() => {
      this.handleSyncScheduled = false;
      if (this.cleanupFn && this.currentHandle !== this.registeredHandle) {
        this.reregister();
      }
    });
  }

  private get currentHandle():HTMLElement|null {
    return this.hasHandleTarget ? this.handleTarget : null;
  }

  move(event:ActionEvent):void {
    const item = this.activatableMenuItem(event);
    if (!item || !isOrderableItem(this.element)) return;

    const { direction } = event.params;
    if (isMoveDirection(direction)) {
      const scopeOwner = item.closest(`[${sortableScopeCountAttribute}]`);
      this.root?.moveInDirection(this.element, direction, scopeOwner instanceof HTMLElement ? scopeOwner : null);
    }
  }

  moveToDestination(event:ActionEvent):void {
    const item = this.activatableMenuItem(event);
    const form = item?.querySelector('form');
    if (form) {
      this.root?.moveToDestination(form);
    }
  }

  private activatableMenuItem(event:ActionEvent):HTMLElement|null {
    const item = event.currentTarget;
    if (!this.hasMenuElement || !(item instanceof HTMLElement)) return null;
    if (this.menuElement.isItemDisabled(item) || this.menuElement.isItemHidden(item)) return null;

    return item;
  }

  // The focus host is the consumer's business: Backlogs puts the tab stop on
  // the card inside the row, another consumer may focus the row itself.
  focusItem():void {
    (this.hasFocusTarget ? this.focusTarget : this.element).focus();
  }

  // Called by the root controller's outlet-connected callback.
  connectRoot(root:SortableListsRoot):void {
    this.root = root;
  }

  disconnectRoot():void {
    this.root = undefined;
  }

  // Re-establish the Pragmatic DnD registration from controller state. Called
  // by the root controller after a morph: a morph can leave an element carrying
  // Pragmatic's internal drop-target marker attribute without a live registry
  // entry, and Pragmatic silently aborts its drop-target search at such an
  // element — every row underneath it stops accepting drops.
  reregister():void {
    this.cleanupFn?.();
    this.register();
  }

  private register():void {
    this.registeredHandle = this.currentHandle;
    this.cleanupFn = combine(
      // A non-movable item registers no draggable but stays a drop target:
      // its movable neighbors still anchor on it. Nor does any item of a root
      // that only selects.
      isOrderableItem(this.element) && !dragDisabledByRoot(this.element) ? this.registerDraggable() : () => undefined,
      this.registerDropTarget(),
    );
  }

  // Both values are required: an item with an empty id can never be persisted,
  // and an empty type would never match a list's accepted type, so it could
  // neither be dropped nor anchor a drop. Surface that wiring mistake.
  private warnOnMissingValues():void {
    if (!this.hasIdValue) {
      console.warn(
        'sortable-lists--item is missing its required id value (data-sortable-lists--item-id-value); it cannot be moved.',
        this.element,
      );
    }

    if (!this.hasTypeValue) {
      console.warn(
        'sortable-lists--item is missing its required type value (data-sortable-lists--item-type-value); it cannot be moved.',
        this.element,
      );
    }
  }

  private registerDraggable():CleanupFn {
    const draggableCleanup = draggable({
      element: this.element,
      ...(this.registeredHandle ? { dragHandle: this.registeredHandle } : {}),
      // Native drag data for consumers outside this window (other browser
      // windows, editors, chat apps). Optional: items without an external
      // URL expose nothing, exactly as before.
      ...(this.hasExternalUrlValue && this.externalUrlValue !== '' ? {
        getInitialDataForExternal: () => this.externalDragData(),
      } : {}),
      canDrag: ({ input }) => {
        const { root } = this;
        if (root == null || root.busy || !this.canDragFromPoint(input.clientX, input.clientY)) {
          return false;
        }

        // After the point check: a press on a button inside the card must
        // not announce an oversized batch for a drag that never starts.
        return !root.beginDrag(this.element).refused;
      },
      getInitialData: () => this.getItemData(),
      onDragStart: () => {
        // The root's monitor starts its session and marks the batch. The item
        // marks itself only when the root lost its session after permitting
        // the drag, such as a disconnect in between.
        if (!this.root?.dragSession) {
          markDragSource(this.element);
        }
        // Cancels drops landing outside registered drop targets. This also
        // guards the external data channel: a misdropped card carrying
        // text/uri-list would otherwise navigate the current tab to that URL.
        preventUnhandled.start();
      },
      onDrop: () => {
        this.externalUrlCount = 0;
        preventUnhandled.stop();
        this.clearDropIndicator();
        // The root's monitor ends the session and clears every mark under
        // it; the item cleans up only the mark it set itself above.
        if (!this.root?.dragSession) {
          clearDragSource(this.element);
        }
      },
      onGenerateDragPreview: ({ location, nativeSetDragImage }) => {
        // Pragmatic dispatches this before onDragStart, so the batch is
        // frozen here, in time for the preview to show its size.
        const dragSession = this.root?.dragSession;
        dragSession?.freeze();
        const batchSize = dragSession?.frozenSize ?? 1;

        if (!this.hasPreviewTarget) {
          return;
        }

        const showBatchBadge = batchSize === 1 || !this.platformBadgesBatch(batchSize);
        const sourceRect = this.previewTarget.getBoundingClientRect();
        const badgeAnchor = batchSize > 1 && showBatchBadge
          ? {
            x: Math.max(0, Math.min(location.current.input.clientX - sourceRect.left, sourceRect.width)),
            y: Math.max(0, Math.min(location.current.input.clientY - sourceRect.top, sourceRect.height)),
          }
          : undefined;

        setCustomNativeDragPreview({
          nativeSetDragImage,
          // preserveOffsetOnSource assumes the card sits at the container's
          // origin, but a batch preview pads the container's top for the
          // badge overhang and shifts the card down by it. Measured off the
          // container, so the stylesheet stays the single source of the
          // geometry; a single-card preview measures 0.
          getOffset: (args) => {
            const offset = preserveOffsetOnSource({
              element: this.previewTarget,
              input: location.current.input,
            })(args);

            return {
              x: offset.x,
              // A detached container's computed style resolves empty.
              y: offset.y + (parseFloat(getComputedStyle(args.container).paddingTop) || 0),
            };
          },
          render: ({ container }) => renderDragPreview({
            previewTarget: this.previewTarget,
            sourceElement: this.element,
            container,
            batchSize,
            showBatchBadge,
            badgeAnchor,
          }),
        });
      },
    });

    return combine(suspendDraggableWhileEditing(this.element), draggableCleanup);
  }

  private registerDropTarget():CleanupFn {
    return dropTargetForElements({
      element: this.element,
      canDrop: ({ source }) => {
        const { root } = this;
        if (root == null || root.busy) {
          return false;
        }

        // Same-type proxy: an item sits in a list, so its own type is one the
        // list accepts, and matching the dragged type against this item's type
        // needs no list lookup. This assumes every item's type is among its
        // list's accepted types; if a mixed-type list ever held an item of a
        // non-accepted type, this target would accept a drop the list rejects,
        // resolving to a silent no-op. Holds today (one type per list).
        return isItemFromRoot(root.element, source.data)
          && source.data.itemId !== this.idValue
          && source.data.type === this.typeValue
          && !isDragSource(this.element)
          && permittedDestinationsAllowDrop(source.data, this.root?.ownerDestinationOf(this.element) ?? null);
      },
      // Only the identity a drop needs; the batch-aware fields are computed
      // for the dragged source alone.
      getData: ({ input }) => attachClosestEdge(
        sortableItemIdentity({ itemId: this.idValue, type: this.typeValue }),
        { element: this.element, input, allowedEdges: ['top', 'bottom'] },
      ),
      getIsSticky: ({ input }) => this.isWithinRowsSpan(input),
      onDragEnter: ({ self }) => {
        const closestEdge = extractClosestEdge(self.data);
        this.renderDropIndicator(closestEdge);
      },
      onDrag: ({ self }) => {
        const closestEdge = extractClosestEdge(self.data);
        this.renderDropIndicator(closestEdge);
      },
      onDragLeave: () => {
        this.clearDropIndicator();
      },
      onDrop: () => {
        this.clearDropIndicator();
      },
    });
  }

  private canDragFromPoint(clientX:number, clientY:number):boolean {
    const target = this.element.ownerDocument.elementFromPoint(clientX, clientY);

    if (!(target instanceof Element) || !this.element.contains(target)) {
      return true;
    }

    const dragHandle = this.hasHandleTarget ? this.handleTarget : this.element;

    return closestDragBlockingElement(target, dragHandle) == null;
  }

  // Stickiness bridges the gaps between rows so the drop indicator does not
  // flicker while the pointer crosses them. Above the first row (the list
  // header) or below the last row (empty space) the pointer has left the rows
  // region, and the list's configured drop position must take over, so the
  // sticky target lets go there. Rows are direct children of the owning
  // list's rows container, resolved through the root; the item's own parent
  // element is only a fallback for a rootless item (not yet wired to one).
  private isWithinRowsSpan(input:Input):boolean {
    const rowsContainer = this.root?.ownerRowsContainer(this.element) ?? this.element.parentElement;
    const firstRow = rowsContainer?.firstElementChild;
    const lastRow = rowsContainer?.lastElementChild;

    if (!firstRow || !lastRow) {
      return false;
    }

    return input.clientY >= firstRow.getBoundingClientRect().top
      && input.clientY <= lastRow.getBoundingClientRect().bottom;
  }

  // Our count would repeat the platform's only when every batch member
  // became one of its dragged URLs.
  private platformBadgesBatch(batchSize:number):boolean {
    return platformBadgesMultiUrlDrags()
      && this.externalUrlCount > 1
      && this.externalUrlCount === batchSize;
  }

  // Every member of the prospective batch, so an external drop receives the
  // whole block; text/html joins in as one link per labeled member.
  private externalDragData():Record<string, string> {
    const members = this.root?.dragSession?.members ?? [this.element];
    const entries = members
      .map((member) => ({ url: resolveItemExternalUrl(member), label: resolveItemLabel(member) }))
      .filter((entry):entry is { url:string; label:string|null } => entry.url !== null);
    const urls = entries.map((entry) => entry.url);
    this.externalUrlCount = urls.length;
    const data:Record<string, string> = {
      'text/uri-list': formatURLsForExternal(urls),
      'text/plain': urls.join('\n'),
    };

    const links = entries.flatMap((entry) => {
      const href = entry.label ? webLinkHref(entry.url) : null;
      if (!href) {
        return [];
      }
      const anchor = this.element.ownerDocument.createElement('a');
      anchor.href = href;
      anchor.textContent = entry.label;
      return [anchor.outerHTML];
    });
    if (links.length > 0) {
      data['text/html'] = links.join('<br>');
    }

    return data;
  }

  private getItemData():SortableDragSourceData {
    const dragSession = this.root?.dragSession;

    return sortableDragSourceData({
      itemId: this.idValue,
      type: this.typeValue,
      rootElement: this.root?.element ?? null,
      permittedDestinations: dragSession
        ? dragSession.permittedDestinations()
        : this.unbatchedPermittedDestinations(),
    });
  }

  // Without a session the item cannot name its own list, so anything short
  // of free movement leaves it accepting nothing.
  private unbatchedPermittedDestinations():DestinationIdentity[]|null {
    return itemMobility(this.element) === 'free' ? null : [];
  }

  private renderDropIndicator(edge:Edge|null) {
    const currentEdge = this.dropIndicatorElement?.dataset.dropPosition;
    const currentOwner = this.dropIndicatorElement?.dataset.dropPositionOwner;
    const nextIndicator = edge ? this.resolveDropIndicator(edge) : null;

    if (
      currentOwner === this.idValue &&
      nextIndicator &&
      this.dropIndicatorElement === nextIndicator.element &&
      currentEdge === nextIndicator.edge
    ) {
      return;
    }

    this.clearDropIndicator();

    if (nextIndicator) {
      this.renderDropIndicatorOn(nextIndicator.element, nextIndicator.edge);
    }
  }

  private resolveDropIndicator(edge:Edge):{ element:HTMLElement; edge:Edge } {
    if (edge !== 'bottom') {
      return { element: this.element, edge };
    }

    let next = this.element.nextElementSibling;
    while (next instanceof HTMLElement && next.matches(sortableItemSelector) && isDragSource(next)) {
      next = next.nextElementSibling;
    }

    if (next instanceof HTMLElement && next.matches(sortableItemSelector)) {
      return { element: next, edge: 'top' };
    }

    return { element: this.element, edge };
  }

  private renderDropIndicatorOn(element:HTMLElement, edge:Edge):void {
    this.dropIndicatorElement = element;
    element.dataset.dropPosition = edge;
    element.dataset.dropPositionOwner = this.idValue;
  }

  private clearDropIndicator() {
    if (!this.dropIndicatorElement) {
      return;
    }

    if (this.dropIndicatorElement.dataset.dropPositionOwner === this.idValue) {
      delete this.dropIndicatorElement.dataset.dropPosition;
      delete this.dropIndicatorElement.dataset.dropPositionOwner;
    }

    this.dropIndicatorElement = undefined;
  }

  private refreshMoveMenuAvailability():void {
    const root = this.root;
    if (!root || !this.hasMenuElement) {
      return;
    }

    // Null availability means the item is not in a list yet; leave the menu
    // alone until the outlet wiring settles.
    const availability = root.moveAvailability(this.element);
    if (!availability) {
      return;
    }

    let available = 0;
    for (const item of this.moveItemTargets) {
      // Outside a Stimulus action there is no event.params, so read the
      // param's backing attribute directly.
      const direction = item.getAttribute(`data-${this.identifier}-direction-param`);
      const enabled = isMoveDirection(direction) && availability[direction];
      this.setAvailability(item, enabled);
      if (enabled) {
        available += 1;
      }
    }

    if (this.hasMoveMenuTarget) {
      this.refreshMoveMenu(root, available > 0);
    }

    this.refreshMoveDivider();
  }

  private refreshMoveMenu(root:SortableListsRoot, available:boolean):void {
    const moveMenu = this.moveMenuTarget;
    if (isLocked(moveMenu)) {
      return;
    }

    const blocked = !available && root.actionScopeFor(this.element).items.length > 1;
    if (blocked) {
      this.moveUnavailableTargets.forEach((item) => this.menuElement.showItem(item));
      this.hideMenuItem(moveMenu);
      return;
    }

    if (!this.hideUnavailableValue && this.menuElement.isItemHidden(moveMenu)) {
      this.menuElement.showItem(moveMenu);
    }

    this.setAvailability(moveMenu, available);
    this.moveUnavailableTargets.forEach((item) => this.hideMenuItem(item));
  }

  // Focus left on a hidden item drops to the body and Primer light-dismisses
  // the menu, so it moves to a visible item of the same menu first. Primer
  // focuses the first item as the list loads, which can be the one to hide.
  private hideMenuItem(item:HTMLElement):void {
    if (item.contains(document.activeElement)) {
      const list = item.closest('[role="menu"]');
      const visible = Array.from(list?.querySelectorAll<HTMLElement>('[role="menuitem"]') ?? [])
        .find((other) => !item.contains(other) && other.closest('[role="menu"]') === list && !other.closest('[hidden]'));
      visible?.focus();
    }

    this.menuElement.hideItem(item);
  }

  // The divider that opens the move group is rendered server-side from a
  // permission check alone, so hiding the last entry below it would otherwise
  // leave a separator with nothing to separate. It never goes through
  // setAvailability: `disableItem` writes to the item's `.ActionListContent`,
  // which a divider does not have.
  private refreshMoveDivider():void {
    if (!this.hasMoveDividerTarget) {
      return;
    }

    const divider = this.moveDividerTarget;
    let sibling = divider.nextElementSibling;

    while (sibling) {
      if (sibling.matches('li.ActionListItem:not([hidden])')) {
        divider.removeAttribute('hidden');
        return;
      }

      sibling = sibling.nextElementSibling;
    }

    divider.setAttribute('hidden', 'hidden');
  }

  // Availability goes through the action-menu element's API: disableItem sets the
  // ActionListItem--disabled class plus aria-disabled on the item's content, and
  // hideItem toggles hidden. It operates on any descendant li, including the ones
  // in the nested move submenu. Default is hide; hideUnavailable=false switches to disable.
  private setAvailability(item:HTMLElement, available:boolean):void {
    const menu = this.menuElement;
    if (isLocked(item)) {
      return;
    }

    if (this.hideUnavailableValue) {
      if (available) {
        menu.showItem(item);
      } else {
        menu.hideItem(item);
      }
    } else if (available) {
      menu.enableItem(item);
    } else {
      menu.disableItem(item);
    }
  }
}
