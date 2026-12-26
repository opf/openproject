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

import { attachClosestEdge } from '@atlaskit/pragmatic-drag-and-drop-hitbox/closest-edge/attach-closest-edge';
import { extractClosestEdge } from '@atlaskit/pragmatic-drag-and-drop-hitbox/closest-edge/extract-closest-edge';
import { type Edge } from '@atlaskit/pragmatic-drag-and-drop-hitbox/types';
import { combine } from '@atlaskit/pragmatic-drag-and-drop/utils/combine';
import { draggable, dropTargetForElements } from '@atlaskit/pragmatic-drag-and-drop/adapter/element-adapter';
import { formatURLsForExternal } from '@atlaskit/pragmatic-drag-and-drop/utils/format-urls-for-external';
import { preserveOffsetOnSource } from '@atlaskit/pragmatic-drag-and-drop/utils/preserve-offset-on-source';
import { setCustomNativeDragPreview } from '@atlaskit/pragmatic-drag-and-drop/utils/set-custom-native-drag-preview';
import { getElementFromPointWithoutHoneypot } from '@atlaskit/pragmatic-drag-and-drop/get-element-from-point-without-honey-pot';
import { preventUnhandled } from '@atlaskit/pragmatic-drag-and-drop/utils/prevent-unhandled';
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
  type DestinationIdentity,
} from './list-dom';
import { webLinkHref } from './external-data';
import { MenuEvents } from './menu-events';
import { MoveMenu } from './move-menu';
import { renderDragPreview } from './preview';
import { indexedListFor } from './selection';
import { RenderedMenuScope } from './rendered-menu-scope';

type CleanupFn = () => void;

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
  // URLs this drag handed the platform; Pragmatic builds the external payload
  // before the preview.
  private externalUrlCount = 0;

  private menus?:MenuEvents;

  connect():void {
    this.warnOnMissingValues();
    this.register();
    // An optimistic in-list drag leaves the server-rendered direction
    // availability stale, so it is recomputed when the card's own menu opens.
    this.menus = new MenuEvents(
      this.element,
      { opened: () => this.refreshMoveMenuAvailability() },
      (menu) => this.hasMenuElement && menu === this.menuElement,
    );
    this.menus.start();
  }

  disconnect():void {
    // A morph can remove a hovering row mid-drag; without this the drop indicator
    // it owns on a sibling row is never cleared (no onDrop fires, and no other
    // controller may clear a foreign owner), leaving a phantom drop line.
    this.clearDropIndicator();
    this.cleanupFn?.();
    this.cleanupFn = undefined;
    this.menus?.stop();
    this.menus = undefined;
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

  move(event:ActionEvent):void {
    const item = this.moveMenu()?.activatable(event.currentTarget);
    if (!item || !isOrderableItem(this.element)) return;

    const { direction } = event.params;
    if (isMoveDirection(direction)) {
      this.root?.moveInDirection(this.element, direction, RenderedMenuScope.of(item));
    }
  }

  moveToDestination(event:ActionEvent):void {
    const item = this.moveMenu()?.activatable(event.currentTarget);
    const form = item?.querySelector('form');
    if (form) {
      this.root?.moveToDestination(form);
    }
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
    if (indexedListFor(this.element)) return;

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

  // Checks the handle itself instead of passing it to Pragmatic as
  // `dragHandle`, which would bind the element present at registration and
  // miss a handle that a render without a morph replaced.
  private canDragFromPoint(clientX:number, clientY:number):boolean {
    const target = getElementFromPointWithoutHoneypot({ x: clientX, y: clientY });

    if (this.hasHandleTarget) {
      return this.handleTarget.contains(target)
        && closestDragBlockingElement(target, this.handleTarget) == null;
    }

    if (!(target instanceof Element) || !this.element.contains(target)) {
      return true;
    }

    return closestDragBlockingElement(target, this.element) == null;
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
    const moveMenu = this.moveMenu();
    if (!root || !moveMenu) {
      return;
    }

    // Null availability means the item is not in a list yet; leave the menu
    // alone until the outlet wiring settles.
    const availability = root.moveAvailability(this.element);
    if (!availability) {
      return;
    }

    moveMenu.gate(availability, () => {
      const scope = root.actionScopeFor(this.element);
      return scope.kind === 'indexed' ? scope.ids.length : scope.items.length;
    });
  }

  private moveMenu():MoveMenu|null {
    if (!this.hasMenuElement) {
      return null;
    }

    return new MoveMenu(
      this.menuElement,
      {
        items: this.moveItemTargets,
        submenu: this.hasMoveMenuTarget ? this.moveMenuTarget : null,
        divider: this.hasMoveDividerTarget ? this.moveDividerTarget : null,
        explanations: this.moveUnavailableTargets,
      },
      {
        hideUnavailable: this.hideUnavailableValue,
        // Outside a Stimulus action there is no event.params, so the move
        // menu reads the param's backing attribute directly.
        directionAttribute: `data-${this.identifier}-direction-param`,
      },
    );
  }
}
