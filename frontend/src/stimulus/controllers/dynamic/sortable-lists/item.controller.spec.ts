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

// vi.doMock is not hoisted above imports, unlike vi.mock, so the subject
// below is imported dynamically further down, after these calls run.
vi.doMock('@atlaskit/pragmatic-drag-and-drop/utils/combine', () => ({
  combine: vi.fn((...cleanups:(() => void)[]) => vi.fn(() => {
    cleanups.forEach((cleanup) => cleanup());
  })),
}));

vi.doMock('@atlaskit/pragmatic-drag-and-drop/adapter/element-adapter', () => ({
  draggable: vi.fn(() => vi.fn()),
  dropTargetForElements: vi.fn(() => vi.fn()),
  monitorForElements: vi.fn(() => vi.fn()),
}));

vi.doMock('@atlaskit/pragmatic-drag-and-drop/utils/prevent-unhandled', () => ({
  preventUnhandled: {
    start: vi.fn(),
    stop: vi.fn(),
  },
}));

vi.doMock('@atlaskit/pragmatic-drag-and-drop/utils/set-custom-native-drag-preview', () => ({
  setCustomNativeDragPreview: vi.fn(),
}));

import { attachClosestEdge } from '@atlaskit/pragmatic-drag-and-drop-hitbox/closest-edge/attach-closest-edge';
import type { draggable as draggableFn, dropTargetForElements as dropTargetForElementsFn } from '@atlaskit/pragmatic-drag-and-drop/adapter/element-adapter';
import type { setCustomNativeDragPreview as setCustomNativeDragPreviewFn } from '@atlaskit/pragmatic-drag-and-drop/utils/set-custom-native-drag-preview';
import type { preventUnhandled as preventUnhandledType } from '@atlaskit/pragmatic-drag-and-drop/utils/prevent-unhandled';
import { fireEvent, within } from '@testing-library/dom';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import type { ActionEvent } from '@hotwired/stimulus';
import type ItemControllerType from './item.controller';
import type { SortableListsRoot } from './drag-and-drop';
import type { ActionScope } from './selection-orchestrator';
import type { DestinationIdentity } from './list-dom';
import { type SelectionItem } from 'core-common/batch-selection';
import { DragSession, type DragSessionHost } from './drag-session';
import { usePlatform } from 'core-common/testing/platform';
import { type Mock } from 'vitest';

// The method is a mock property rather than a method signature, so tests
// may read the spy without binding it.
type FakeRoot = Omit<SortableListsRoot, 'beginDrag'> & { beginDrag:Mock<(itemElement:HTMLElement) => DragSession> };

describe('Sortable lists item controller', () => {
  let draggable:typeof draggableFn;
  let dropTargetForElements:typeof dropTargetForElementsFn;
  let preventUnhandled:typeof preventUnhandledType;
  let setCustomNativeDragPreview:typeof setCustomNativeDragPreviewFn;
  let ItemController:typeof ItemControllerType;
  let sortableDragSourceData:typeof import('./drag-and-drop').sortableDragSourceData;
  let sortableItemIdentity:typeof import('./drag-and-drop').sortableItemIdentity;

  interface TestItemController {
    renderDropIndicator(edge:'top'|'bottom'|null):void;
    clearDropIndicator():void;
    disconnect():void;
  }

  beforeAll(async () => {
    ({ draggable, dropTargetForElements } = await import('@atlaskit/pragmatic-drag-and-drop/adapter/element-adapter'));
    ({ preventUnhandled } = await import('@atlaskit/pragmatic-drag-and-drop/utils/prevent-unhandled'));
    ({ setCustomNativeDragPreview } = await import('@atlaskit/pragmatic-drag-and-drop/utils/set-custom-native-drag-preview'));
    ({ default: ItemController } = await import('./item.controller'));
    ({ sortableDragSourceData, sortableItemIdentity } = await import('./drag-and-drop'));
  });

  function controllerFor(element:HTMLElement) {
    const controller = Object.create(ItemController.prototype) as unknown as TestItemController;

    Object.defineProperty(controller, 'element', { value: element });
    Object.defineProperty(controller, 'idValue', { value: '1' });
    Object.defineProperty(controller, 'typeValue', { value: 'item' });

    return controller;
  }

  function fakeRoot(
    element:HTMLElement = document.createElement('div'),
    {
      busy = false,
      ownerDestination = null,
      ownerRowsContainer = () => null,
      maxBatchSize = 0,
      prospectiveMembers = (item:HTMLElement) => [item],
      frozenMembers = ():SelectionItem[]|null => null,
      // Two owned lists by default: with one, a confined member would permit
      // every list and read as unrestricted.
      ownedDestinations = [ownerDestination, { type: 'item', id: 'elsewhere' }]
        .filter((destination):destination is DestinationIdentity => destination !== null),
    }:{
      busy?:boolean;
      ownerDestination?:DestinationIdentity|null;
      ownerRowsContainer?:(itemElement:HTMLElement) => HTMLElement|null;
      maxBatchSize?:number;
      prospectiveMembers?:(itemElement:HTMLElement) => HTMLElement[];
      frozenMembers?:(itemElement:HTMLElement) => SelectionItem[]|null;
      ownedDestinations?:DestinationIdentity[];
    } = {},
  ):FakeRoot {
    Object.defineProperty(element, 'isConnected', { value: true, configurable: true });
    const host:DragSessionHost = {
      rootElement: element,
      maxBatchSize,
      prospectiveMembers,
      frozenMembers,
      ownedDestinations: () => ownedDestinations,
      liveOwnerDestinationOf: () => ownerDestination,
    };

    // Mirrors the real root: one session at a time, a refused one not kept.
    let dragSession:DragSession|null = null;
    const beginDrag = vi.fn((itemElement:HTMLElement) => {
      dragSession?.end();
      const session = new DragSession(host, itemElement);
      dragSession = session.refused ? null : session;
      return session;
    });

    return {
      element,
      busy,
      actionScopeFor: vi.fn(():ActionScope => ({ kind: 'refused', items: [] })),
      selectForAction: vi.fn(():ActionScope => ({ kind: 'refused', items: [] })),
      moveToDestination: vi.fn(),
      moveInDirection: vi.fn(),
      moveAvailability: vi.fn(() => null),
      ownerRowsContainer: vi.fn(ownerRowsContainer),
      ownerDestinationOf: vi.fn(() => ownerDestination),
      beginDrag,
      get dragSession():DragSession|null {
        return dragSession;
      },
    };
  }

  // Pragmatic asks canDrag before it builds payloads, renders the preview or
  // starts the drag; the item begins its session there. The pointer lands on
  // the handle, or on nothing for an item without one, so the point check
  // passes.
  function permitDrag(element:HTMLElement, root:FakeRoot):DragSession {
    const handle = element.querySelector('[data-sortable-lists--item-target~="handle"]');
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue(handle ? [handle] : []);
    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element, dragHandle: null, input: { clientX: 10, clientY: 10 } as never,
    })).toBe(true);

    return root.beginDrag.mock.results.at(-1)!.value as DragSession;
  }

  function connectedControllerFor(
    element:HTMLElement,
    {
      handle = null,
      root = fakeRoot(),
      externalUrl = null,
      label = null,
      mobility = 'free',
    }:{
      handle?:HTMLElement|null;
      root?:SortableListsRoot|null;
      externalUrl?:string|null;
      label?:string|null;
      mobility?:string;
    } = {},
  ) {
    const controller = Object.create(ItemController.prototype) as InstanceType<typeof ItemControllerType>;

    Object.defineProperty(controller, 'element', { value: element });
    Object.defineProperty(controller, 'idValue', { value: '123' });
    Object.defineProperty(controller, 'hasIdValue', { value: true });
    Object.defineProperty(controller, 'typeValue', { value: 'item' });
    Object.defineProperty(controller, 'hasTypeValue', { value: true });
    Object.defineProperty(controller, 'externalUrlValue', { value: externalUrl ?? '' });
    Object.defineProperty(controller, 'hasExternalUrlValue', { value: externalUrl !== null });
    // Written to the element, not stubbed as a controller property: the
    // controller reads mobility through list-dom's parser, which stubbing
    // would bypass. The same goes for id, type, external URL and label: the
    // batch-aware external payload reads every member off the DOM, not off
    // this card's own controller instance.
    element.setAttribute('data-controller', 'sortable-lists--item');
    element.setAttribute('data-sortable-lists--item-id-value', '123');
    element.setAttribute('data-sortable-lists--item-type-value', 'item');
    element.setAttribute('data-sortable-lists--item-mobility-value', mobility);
    if (externalUrl !== null) {
      element.setAttribute('data-sortable-lists--item-external-url-value', externalUrl);
    }
    if (label !== null) {
      element.setAttribute('data-sortable-lists--item-label-value', label);
    }
    Object.defineProperty(controller, 'hasHandleTarget', { value: handle !== null });
    if (handle) {
      Object.defineProperty(controller, 'handleTarget', { value: handle });
    }

    controller.connect();
    if (root) {
      controller.connectRoot(root);
    }

    return controller;
  }

  function draggableArgs(element = document.createElement('article')) {
    return {
      dragHandle: null,
      element,
      input: {} as never,
    };
  }

  function dragEventPayload(element = document.createElement('article')) {
    return {
      location: { current: { input: { clientX: 0, clientY: 0 } } } as never,
      source: {
        data: {},
        dragHandle: null,
        element,
      },
    };
  }

  beforeEach(() => {
    vi.clearAllMocks();
    vi.mocked(dropTargetForElements).mockImplementation(({ element }) => {
      element.setAttribute('data-drop-target-for-element', 'true');

      return vi.fn(() => {
        element.removeAttribute('data-drop-target-for-element');
      });
    });
    // Mirrors the real adapter's addAttribute side effect, so movability tests
    // can assert on the same `draggable` attribute Pragmatic marks in production.
    vi.mocked(draggable).mockImplementation(({ element }) => {
      element.setAttribute('draggable', 'true');

      return vi.fn(() => {
        element.removeAttribute('draggable');
      });
    });
  });

  function connectItem({ id, type }:{ id:string; type:string }) {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const controller = Object.create(ItemController.prototype) as InstanceType<typeof ItemControllerType>;

    Object.defineProperty(controller, 'element', { value: document.createElement('li') });
    Object.defineProperty(controller, 'idValue', { value: id });
    Object.defineProperty(controller, 'hasIdValue', { value: id !== '' });
    Object.defineProperty(controller, 'typeValue', { value: type });
    Object.defineProperty(controller, 'hasTypeValue', { value: type !== '' });

    Object.defineProperty(controller, 'hasHandleTarget', { value: false });

    controller.connect();

    return warn;
  }

  it('registers a drag source', () => {
    const element = document.createElement('li');

    connectedControllerFor(element);

    expect(draggable).toHaveBeenCalledWith(expect.objectContaining({ element }));
  });

  it('warns when connected without an item id', () => {
    const warn = connectItem({ id: '', type: 'work_package' });

    expect(warn).toHaveBeenCalledWith(expect.stringContaining('id'), expect.anything());
  });

  it('warns when connected without an item type', () => {
    const warn = connectItem({ id: '123', type: '' });

    expect(warn).toHaveBeenCalledWith(expect.stringContaining('type'), expect.anything());
  });

  it('does not warn when id and type are both present', () => {
    const warn = connectItem({ id: '123', type: 'work_package' });

    expect(warn).not.toHaveBeenCalled();
  });

  it('re-establishes registrations and the marker attribute on reregister', () => {
    const element = document.createElement('li');
    const controller = connectedControllerFor(element);

    controller.reregister();

    expect(draggable).toHaveBeenCalledTimes(2);
    expect(dropTargetForElements).toHaveBeenCalledTimes(2);
    // The mocked cleanup strips the marker attribute, so its presence shows the
    // fresh registration ran after the stale one was cleaned up.
    expect(element.getAttribute('data-drop-target-for-element')).toEqual('true');
  });

  it('suspends dragging while a text field in the item has focus', () => {
    const element = document.createElement('li');
    const input = document.createElement('input');
    input.type = 'text';
    element.appendChild(input);
    connectedControllerFor(element);

    fireEvent.focusIn(input);

    expect(element).toHaveAttribute('draggable', 'false');

    fireEvent.focusOut(input, { relatedTarget: null });

    expect(element).toHaveAttribute('draggable', 'true');
  });

  it('stays suspended when re-registered while a text field has focus', () => {
    const element = document.createElement('li');
    const input = document.createElement('input');
    input.type = 'text';
    element.appendChild(input);
    document.body.appendChild(element);
    const controller = connectedControllerFor(element);
    input.focus();
    expect(input).toHaveFocus();

    controller.reregister();

    expect(element).toHaveAttribute('draggable', 'false');

    element.remove();
  });

  it('does not restore the draggable attribute after disconnect', () => {
    const element = document.createElement('li');
    const input = document.createElement('input');
    input.type = 'text';
    element.appendChild(input);
    const controller = connectedControllerFor(element);

    fireEvent.focusIn(input);
    controller.disconnect();
    fireEvent.pointerDown(input);

    expect(element).not.toHaveAttribute('draggable');
  });

  it('marks the closest edge while dragging over an item', () => {
    const element = document.createElement('article');
    const controller = controllerFor(element);

    controller.renderDropIndicator('top');

    expect(element.dataset.dropPosition).toEqual('top');
  });

  it('marks the closest edge on the containing row when present', () => {
    const element = document.createElement('li');
    const controller = controllerFor(element);

    element.classList.add('Box-row');

    controller.renderDropIndicator('top');

    expect(element.dataset.dropPosition).toEqual('top');
  });

  it('renders the bottom edge as the next row top edge when both describe the same insertion point', () => {
    const element = document.createElement('li');
    const nextElement = document.createElement('li');
    const controller = controllerFor(element);

    element.setAttribute('data-sortable-lists--item-id-value', '1');
    nextElement.setAttribute('data-sortable-lists--item-id-value', '2');
    document.body.append(element, nextElement);

    controller.renderDropIndicator('bottom');

    expect(element.hasAttribute('data-drop-position')).toBe(false);
    expect(nextElement.dataset.dropPosition).toEqual('top');
  });

  it('skips every consecutive dragged sibling when placing the indicator below a row', () => {
    const list = document.createElement('ul');
    const [row, mateOne, mateTwo, after] = ['1', '2', '3', '4'].map((id) => {
      const li = document.createElement('li');
      li.setAttribute('data-controller', 'sortable-lists--item');
      li.setAttribute('data-sortable-lists--item-id-value', id);
      li.setAttribute('data-sortable-lists--item-type-value', 'item');
      return li;
    });
    mateOne.setAttribute('data-dragging', 'source');
    mateTwo.setAttribute('data-dragging', 'source');
    list.append(row, mateOne, mateTwo, after);
    connectedControllerFor(row, { root: fakeRoot() });

    vi.spyOn(row, 'getBoundingClientRect').mockReturnValue({
      top: 0, bottom: 100, left: 0, right: 100, width: 100, height: 100, x: 0, y: 0, toJSON: () => ({}),
    });

    // Built the same way Pragmatic's own attachClosestEdge does, so the edge
    // lives under its private symbol key rather than a plain property.
    const data = attachClosestEdge(sortableItemIdentity({ itemId: '1', type: 'item' }), {
      element: row,
      input: { clientX: 10, clientY: 90 } as never,
      allowedEdges: ['top', 'bottom'],
    });

    vi.mocked(dropTargetForElements).mock.lastCall?.[0].onDragEnter?.({
      self: { data },
    } as never);

    expect(after.dataset.dropPosition).toBe('top');
    expect(mateOne.dataset.dropPosition).toBeUndefined();
  });

  it('removes the drop position when leaving an item', () => {
    const element = document.createElement('li');
    const nextElement = document.createElement('li');
    const controller = controllerFor(element);

    element.setAttribute('data-sortable-lists--item-id-value', '1');
    nextElement.setAttribute('data-sortable-lists--item-id-value', '2');
    document.body.append(element, nextElement);

    controller.renderDropIndicator('bottom');
    controller.clearDropIndicator();

    expect(element.hasAttribute('data-drop-position')).toBe(false);
    expect(nextElement.hasAttribute('data-drop-position')).toBe(false);
  });

  it('does not clear an indicator owned by another item controller', () => {
    const element = document.createElement('li');
    const nextElement = document.createElement('li');
    const controller = controllerFor(element);

    element.setAttribute('data-sortable-lists--item-id-value', '1');
    nextElement.setAttribute('data-sortable-lists--item-id-value', '2');
    document.body.append(element, nextElement);

    controller.renderDropIndicator('bottom');
    nextElement.dataset.dropPosition = 'top';
    nextElement.dataset.dropPositionOwner = '2';

    controller.clearDropIndicator();

    expect(nextElement.dataset.dropPosition).toEqual('top');
    expect(nextElement.dataset.dropPositionOwner).toEqual('2');
  });

  it('clears its own drop indicator when the item disconnects mid-drag', () => {
    const element = document.createElement('li');
    const nextElement = document.createElement('li');
    const controller = controllerFor(element);

    element.setAttribute('data-sortable-lists--item-id-value', '1');
    nextElement.setAttribute('data-sortable-lists--item-id-value', '2');
    document.body.append(element, nextElement);

    controller.renderDropIndicator('bottom');
    expect(nextElement.dataset.dropPosition).toEqual('top');

    // A list-refresh morph removes the hovering row: its controller disconnects
    // without an onDrop, so the indicator it owns on the sibling must be cleared
    // here or it lingers forever.
    controller.disconnect();

    expect(nextElement.hasAttribute('data-drop-position')).toBe(false);
    expect(nextElement.hasAttribute('data-drop-position-owner')).toBe(false);
  });

  describe('sticky drop target boundaries', () => {
    afterEach(() => {
      document.body.replaceChildren();
    });

    function mountedRows() {
      const list = document.createElement('ul');
      list.style.cssText = 'margin:0;padding:0;list-style:none;';

      const rows = ['1', '2', '3'].map(() => {
        const row = document.createElement('li');
        row.style.cssText = 'display:block;height:30px;margin:0 0 10px 0;';
        list.append(row);
        return row;
      });

      document.body.append(list);
      return rows;
    }

    function stickyAt(element:HTMLElement, clientY:number) {
      return vi.mocked(dropTargetForElements).mock.lastCall?.[0].getIsSticky?.({
        element,
        input: { clientY } as never,
        source: {
          data: {},
          element: document.createElement('article'),
        } as never,
      });
    }

    it('keeps the item drop target active while moving through row gaps', () => {
      const [first, second] = mountedRows();

      connectedControllerFor(first);

      const gapY = (first.getBoundingClientRect().bottom + second.getBoundingClientRect().top) / 2;
      expect(stickyAt(first, gapY)).toBe(true);
    });

    it('releases the sticky target above the first row, where the list header sits', () => {
      const [first] = mountedRows();

      connectedControllerFor(first);

      expect(stickyAt(first, first.getBoundingClientRect().top - 5)).toBe(false);
    });

    it('releases the sticky target below the last row, over the empty space', () => {
      const [first, , third] = mountedRows();

      connectedControllerFor(first);

      expect(stickyAt(first, third.getBoundingClientRect().bottom + 5)).toBe(false);
    });

    it('releases the sticky target once the row is detached from a rows container', () => {
      const row = document.createElement('li');

      connectedControllerFor(row);

      expect(stickyAt(row, 0)).toBe(false);
    });

    it('uses the root-resolved rows container when the DOM parent is not the rows container', () => {
      const [first, , third] = mountedRows();
      const list = first.parentElement!;
      // Wrap the item in an intermediate div, so its DOM parent (the wrapper,
      // holding only itself) no longer matches its actual rows container
      // (the list, holding all three rows). Only a root-resolved lookup can
      // still see the full rows span.
      const wrapper = document.createElement('div');
      first.replaceWith(wrapper);
      wrapper.append(first);

      connectedControllerFor(first, { root: fakeRoot(document.createElement('div'), { ownerRowsContainer: () => list }) });

      // Reachable only if the sticky bounds span the whole list (root-resolved);
      // the DOM-parent fallback (the one-row wrapper) would release well before it.
      expect(stickyAt(first, third.getBoundingClientRect().bottom - 1)).toBe(true);
    });
  });

  it('exposes only identity and edge as drop-target data', () => {
    const element = document.createElement('article');
    connectedControllerFor(element, { root: fakeRoot() });

    const data = vi.mocked(dropTargetForElements).mock.lastCall?.[0].getData?.({
      element, input: { clientX: 0, clientY: 0 } as never, source: {} as never,
    });

    expect(data).toEqual(expect.objectContaining({ itemId: '123', type: 'item' }));
    expect(Object.keys(data ?? {})).toEqual(['type', 'itemId']);
    expect(data).not.toHaveProperty('rootElement');
    expect(data).not.toHaveProperty('permittedDestinations');
  });

  it('refuses a drop onto a row marked as part of the dragged batch', () => {
    const root = document.createElement('div');
    const targetElement = document.createElement('article');
    targetElement.setAttribute('data-dragging', 'source');
    connectedControllerFor(targetElement, { root: fakeRoot(root) });

    expect(vi.mocked(dropTargetForElements).mock.lastCall?.[0].canDrop?.({
      element: targetElement,
      input: {} as never,
      source: {
        data: sortableDragSourceData({ type: 'item', itemId: '456', rootElement: root }),
        element: document.createElement('article'),
      } as never,
    })).toBe(false);
  });

  it('does not accept itself as an item drop target', () => {
    const root = document.createElement('div');
    const element = document.createElement('article');

    connectedControllerFor(element, { root: fakeRoot(root) });

    expect(vi.mocked(dropTargetForElements).mock.lastCall?.[0].canDrop?.({
      element,
      input: {} as never,
      source: {
        data: sortableDragSourceData({ type: 'item', itemId: '123', rootElement: root }),
        element: document.createElement('article'),
      } as never,
    })).toBe(false);
  });

  it('does not accept drops from another sortable lists root', () => {
    const targetRoot = document.createElement('div');
    const foreignRoot = document.createElement('div');
    const targetElement = document.createElement('article');

    connectedControllerFor(targetElement, { root: fakeRoot(targetRoot) });

    expect(vi.mocked(dropTargetForElements).mock.lastCall?.[0].canDrop?.({
      element: targetElement,
      input: {} as never,
      source: {
        data: sortableDragSourceData({ type: 'item', itemId: '456', rootElement: foreignRoot }),
        element: document.createElement('article'),
      } as never,
    })).toBe(false);
  });

  it('does not accept a drop whose type differs from its own', () => {
    const root = document.createElement('div');
    const targetElement = document.createElement('article');

    connectedControllerFor(targetElement, { root: fakeRoot(root) });

    expect(vi.mocked(dropTargetForElements).mock.lastCall?.[0].canDrop?.({
      element: targetElement,
      input: {} as never,
      source: {
        data: sortableDragSourceData({ type: 'meeting_agenda_item', itemId: '456', rootElement: root }),
        element: document.createElement('article'),
      } as never,
    })).toBe(false);
  });

  it('accepts a same-type drop from another item in its root', () => {
    const root = document.createElement('div');
    const targetElement = document.createElement('article');

    connectedControllerFor(targetElement, { root: fakeRoot(root) });

    expect(vi.mocked(dropTargetForElements).mock.lastCall?.[0].canDrop?.({
      element: targetElement,
      input: {} as never,
      source: {
        data: sortableDragSourceData({ type: 'item', itemId: '456', rootElement: root }),
        element: document.createElement('article'),
      } as never,
    })).toBe(true);
  });

  // A pinned drag may only land in the lists its payload permits. Rows of one
  // keep accepting it (within-list reorder), rows of any other refuse it, and
  // an empty set leaves nothing it may land on.
  describe('a pinned drag source', () => {
    const sprint7:DestinationIdentity = { type: 'sprint', id: '7' };
    const sprint9:DestinationIdentity = { type: 'sprint', id: '9' };

    function canDropOnto(targetElement:HTMLElement, root:HTMLElement, permitted:DestinationIdentity[]) {
      return vi.mocked(dropTargetForElements).mock.lastCall?.[0].canDrop?.({
        element: targetElement,
        input: {} as never,
        source: {
          data: sortableDragSourceData({
            type: 'item',
            itemId: '456',
            rootElement: root,
            permittedDestinations: permitted,
          }),
          element: document.createElement('article'),
        } as never,
      });
    }

    it('still registers a drag source', () => {
      const element = document.createElement('li');

      connectedControllerFor(element, { mobility: 'confined' });

      expect(draggable).toHaveBeenCalledWith(expect.objectContaining({ element }));
    });

    it('is accepted by a row inside a permitted list', () => {
      const root = document.createElement('div');
      const targetElement = document.createElement('article');

      connectedControllerFor(targetElement, { root: fakeRoot(root, { ownerDestination: sprint7 }) });

      expect(canDropOnto(targetElement, root, [sprint7])).toBe(true);
    });

    // The list a morph replaced keeps its identity, so the drop it would have
    // refused on a frozen element still lands.
    it('is accepted by a row whose list was replaced mid-drag', () => {
      const root = document.createElement('div');
      const targetElement = document.createElement('article');

      connectedControllerFor(targetElement, { root: fakeRoot(root, { ownerDestination: { ...sprint7 } }) });

      expect(canDropOnto(targetElement, root, [{ ...sprint7 }])).toBe(true);
    });

    it('is refused by a row outside every permitted list', () => {
      const root = document.createElement('div');
      const targetElement = document.createElement('article');

      connectedControllerFor(targetElement, { root: fakeRoot(root, { ownerDestination: sprint9 }) });

      expect(canDropOnto(targetElement, root, [sprint7])).toBe(false);
    });

    it('is refused everywhere when its payload permits no list', () => {
      const root = document.createElement('div');
      const targetElement = document.createElement('article');

      connectedControllerFor(targetElement, { root: fakeRoot(root, { ownerDestination: sprint7 }) });

      expect(canDropOnto(targetElement, root, [])).toBe(false);
    });
  });

  it('accepts an unrestricted drop from a row of another list', () => {
    const root = document.createElement('div');
    const targetElement = document.createElement('article');

    connectedControllerFor(targetElement, { root: fakeRoot(root) });

    expect(vi.mocked(dropTargetForElements).mock.lastCall?.[0].canDrop?.({
      element: targetElement,
      input: {} as never,
      source: {
        data: sortableDragSourceData({
          type: 'item',
          itemId: '456',
          rootElement: root,
        }),
        element: document.createElement('article'),
      } as never,
    })).toBe(true);
  });

  it('does not accept drops while the root is busy moving another item', () => {
    const root = document.createElement('div');
    const targetElement = document.createElement('article');

    connectedControllerFor(targetElement, { root: fakeRoot(root, { busy: true }) });

    expect(vi.mocked(dropTargetForElements).mock.lastCall?.[0].canDrop?.({
      element: targetElement,
      input: {} as never,
      source: {
        data: sortableDragSourceData({ type: 'item', itemId: '456', rootElement: root }),
        element: document.createElement('article'),
      } as never,
    })).toBe(false);
  });

  it('exposes the external URL as native drag data for external consumers', () => {
    const element = document.createElement('article');

    connectedControllerFor(element, { externalUrl: 'http://example.org/work_packages/123' });

    const externalData = vi.mocked(draggable).mock.lastCall?.[0]
      .getInitialDataForExternal?.(draggableArgs(element));

    expect(externalData).toEqual({
      'text/uri-list': 'http://example.org/work_packages/123',
      'text/plain': 'http://example.org/work_packages/123',
    });
  });

  it('adds a text/html link flavor when the item has a label', () => {
    const element = document.createElement('article');

    connectedControllerFor(element, {
      externalUrl: 'http://example.org/work_packages/123',
      label: 'Feature #123: Card subject',
    });

    const externalData = vi.mocked(draggable).mock.lastCall?.[0]
      .getInitialDataForExternal?.(draggableArgs(element));

    expect(externalData).toEqual({
      'text/uri-list': 'http://example.org/work_packages/123',
      'text/plain': 'http://example.org/work_packages/123',
      'text/html': '<a href="http://example.org/work_packages/123">Feature #123: Card subject</a>',
    });
  });

  it('escapes HTML-sensitive characters in the external link label', () => {
    const element = document.createElement('article');

    connectedControllerFor(element, {
      externalUrl: 'http://example.org/work_packages/123',
      label: '<script>alert("x")</script> & more',
    });

    const externalData = vi.mocked(draggable).mock.lastCall?.[0]
      .getInitialDataForExternal?.(draggableArgs(element));

    expect(externalData?.['text/html']).toBe(
      '<a href="http://example.org/work_packages/123">&lt;script&gt;alert("x")&lt;/script&gt; &amp; more</a>',
    );
  });

  it('keeps a non-web URL out of the text/html flavor', () => {
    const element = document.createElement('article');

    connectedControllerFor(element, {
      externalUrl: 'javascript:alert(1)',
      label: 'Card',
    });

    const externalData = vi.mocked(draggable).mock.lastCall?.[0]
      .getInitialDataForExternal?.(draggableArgs(element));

    expect(externalData).toEqual({
      'text/uri-list': 'javascript:alert(1)',
      'text/plain': 'javascript:alert(1)',
    });
  });

  it('does not expose native external drag data without an external URL', () => {
    const element = document.createElement('article');

    connectedControllerFor(element);

    expect(vi.mocked(draggable).mock.lastCall?.[0].getInitialDataForExternal).toBeUndefined();
  });

  it('does not expose native external drag data for a blank external URL', () => {
    const element = document.createElement('article');

    connectedControllerFor(element, { externalUrl: '' });

    expect(vi.mocked(draggable).mock.lastCall?.[0].getInitialDataForExternal).toBeUndefined();
  });

  it('lists every batch member\'s URL for external consumers', () => {
    const element = document.createElement('article');
    const mate = document.createElement('article');
    mate.setAttribute('data-controller', 'sortable-lists--item');
    mate.setAttribute('data-sortable-lists--item-id-value', '124');
    mate.setAttribute('data-sortable-lists--item-external-url-value', 'http://example.org/work_packages/124');
    mate.setAttribute('data-sortable-lists--item-label-value', 'Mate');
    element.setAttribute('data-sortable-lists--item-external-url-value', 'http://example.org/work_packages/123');
    element.setAttribute('data-sortable-lists--item-label-value', 'Card');

    const root = fakeRoot(undefined, { prospectiveMembers: () => [element, mate] });
    connectedControllerFor(element, {
      externalUrl: 'http://example.org/work_packages/123',
      label: 'Card',
      root,
    });
    permitDrag(element, root);

    const externalData = vi.mocked(draggable).mock.lastCall?.[0].getInitialDataForExternal?.(draggableArgs(element));

    expect(externalData).toEqual({
      'text/uri-list': 'http://example.org/work_packages/123\r\nhttp://example.org/work_packages/124',
      'text/plain': 'http://example.org/work_packages/123\nhttp://example.org/work_packages/124',
      'text/html': '<a href="http://example.org/work_packages/123">Card</a><br><a href="http://example.org/work_packages/124">Mate</a>',
    });
  });

  it('prevents unhandled browser drag feedback while dragging an item', () => {
    const element = document.createElement('article');

    connectedControllerFor(element);

    vi.mocked(draggable).mock.lastCall?.[0].onDragStart?.(dragEventPayload(element));
    expect(preventUnhandled.start).toHaveBeenCalledOnce();

    vi.mocked(draggable).mock.lastCall?.[0].onDrop?.(dragEventPayload(element));
    expect(preventUnhandled.stop).toHaveBeenCalledOnce();
  });

  it('does not start dragging from interactive descendants', () => {
    const element = document.createElement('article');
    const link = document.createElement('a');

    link.href = '/work_packages/123';
    element.appendChild(link);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([link]);
    connectedControllerFor(element);

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element,
      dragHandle: null,
      input: { clientX: 10, clientY: 10 } as never,
    })).toBe(false);
  });

  it('starts dragging from non-interactive descendants', () => {
    const element = document.createElement('article');
    const text = document.createElement('span');

    element.appendChild(text);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([text]);
    connectedControllerFor(element);

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element,
      dragHandle: null,
      input: { clientX: 10, clientY: 10 } as never,
    })).toBe(true);
  });

  it('starts dragging from the focusable drag handle itself', () => {
    const element = document.createElement('li');
    const handle = document.createElement('article');

    handle.tabIndex = 0;
    handle.setAttribute('data-sortable-lists--item-target', 'preview handle');
    element.appendChild(handle);
    document.body.appendChild(element);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([handle]);
    connectedControllerFor(element, { handle });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element,
      dragHandle: handle,
      input: { clientX: 10, clientY: 10 } as never,
    })).toBe(true);

    element.remove();
  });

  it('does not start dragging from outside the drag handle', () => {
    const element = document.createElement('li');
    const handle = document.createElement('article');
    const text = document.createElement('span');

    element.append(handle, text);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([text]);
    connectedControllerFor(element, { handle });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element,
      dragHandle: null,
      input: { clientX: 10, clientY: 10 } as never,
    })).toBe(false);
  });

  it('does not start dragging from an interactive descendant of the drag handle', () => {
    const element = document.createElement('li');
    const handle = document.createElement('article');
    const link = document.createElement('a');

    link.href = '/work_packages/123';
    handle.appendChild(link);
    element.appendChild(handle);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([link]);
    connectedControllerFor(element, { handle });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element,
      dragHandle: null,
      input: { clientX: 10, clientY: 10 } as never,
    })).toBe(false);
  });

  it('does not start a drag from the drag handle when the pointer lands on nothing', () => {
    const element = document.createElement('li');
    const handle = document.createElement('article');

    element.appendChild(handle);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([]);
    connectedControllerFor(element, { handle });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element,
      dragHandle: null,
      input: { clientX: 10, clientY: 10 } as never,
    })).toBe(false);
  });

  it('sees past Pragmatic\'s honey-pot overlay to the drag handle underneath it', () => {
    const element = document.createElement('li');
    const handle = document.createElement('article');
    const honeyPot = document.createElement('div');

    element.appendChild(handle);
    honeyPot.setAttribute('data-pdnd-honey-pot', 'true');
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([honeyPot, handle]);
    connectedControllerFor(element, { handle });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element,
      dragHandle: null,
      input: { clientX: 10, clientY: 10 } as never,
    })).toBe(true);
  });

  it('does not start dragging while the root is busy moving another item', () => {
    const element = document.createElement('article');
    const text = document.createElement('span');
    element.appendChild(text);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([text]);

    connectedControllerFor(element, { root: fakeRoot(document.createElement('div'), { busy: true }) });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element, dragHandle: null, input: { clientX: 10, clientY: 10 } as never,
    })).toBe(false);
  });

  it('refuses the drag when the root refuses it', () => {
    const element = document.createElement('article');
    const text = document.createElement('span');
    element.appendChild(text);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([text]);

    const root = fakeRoot(undefined, {
      maxBatchSize: 1,
      prospectiveMembers: (item) => [item, document.createElement('article')],
    });
    connectedControllerFor(element, { root });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element, dragHandle: null, input: { clientX: 10, clientY: 10 } as never,
    })).toBe(false);
  });

  it('does not begin a session when the pointer is on an interactive descendant', () => {
    const element = document.createElement('article');
    const button = document.createElement('button');
    element.appendChild(button);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([button]);

    const root = fakeRoot(undefined, {
      maxBatchSize: 1,
      prospectiveMembers: (item) => [item, document.createElement('article')],
    });
    connectedControllerFor(element, { root });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element, dragHandle: null, input: { clientX: 10, clientY: 10 } as never,
    })).toBe(false);
    expect(root.beginDrag).not.toHaveBeenCalled();
  });

  it('refuses to drag before the root reference is connected', () => {
    const element = document.createElement('article');
    const text = document.createElement('span');
    element.appendChild(text);
    vi.spyOn(document, 'elementsFromPoint').mockReturnValue([text]);

    connectedControllerFor(element, { root: null });

    expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
      element, dragHandle: null, input: { clientX: 10, clientY: 10 } as never,
    })).toBe(false);
  });

  it('includes the root element in the drag payload', () => {
    const root = document.createElement('div');
    const element = document.createElement('article');
    connectedControllerFor(element, { root: fakeRoot(root) });

    expect(vi.mocked(draggable).mock.lastCall?.[0].getInitialData?.(draggableArgs(element)))
      .toEqual(expect.objectContaining({ itemId: '123', type: 'item', rootElement: root }));
  });

  it('includes the root-resolved permitted destinations in the payload', () => {
    const rootElement = document.createElement('div');
    const element = document.createElement('article');
    const root = fakeRoot(rootElement, { ownerDestination: { type: 'sprint', id: '7' } });
    connectedControllerFor(element, { root, mobility: 'confined' });
    permitDrag(element, root);

    expect(vi.mocked(draggable).mock.lastCall?.[0].getInitialData?.(draggableArgs(element)))
      .toEqual(expect.objectContaining({ permittedDestinations: [{ type: 'sprint', id: '7' }] }));
  });

  // A confined item still defers to the root: the batch it would carry may
  // reach every list, and the item's own mobility must not narrow that.
  it('preserves an unrestricted permitted-destinations answer from the root', () => {
    const rootElement = document.createElement('div');
    const element = document.createElement('article');
    // The one owned list is the item's own, so its confinement restricts nothing.
    const root = fakeRoot(rootElement, {
      ownerDestination: { type: 'sprint', id: '7' },
      ownedDestinations: [{ type: 'sprint', id: '7' }],
    });
    connectedControllerFor(element, { root, mobility: 'confined' });
    permitDrag(element, root);

    expect(vi.mocked(draggable).mock.lastCall?.[0].getInitialData?.(draggableArgs(element)))
      .toEqual(expect.objectContaining({ permittedDestinations: null }));
  });

  // Rootless, so the item's own mobility is the whole answer: free accepts
  // every list, and a confined one cannot name the list it sits in.
  it('permits every list for a rootless free item', () => {
    const element = document.createElement('article');
    connectedControllerFor(element);

    expect(vi.mocked(draggable).mock.lastCall?.[0].getInitialData?.(draggableArgs(element)))
      .toEqual(expect.objectContaining({ permittedDestinations: null }));
  });

  // The permitted destinations are the root's batch-aware answer, not the
  // item's own mobility: a free card dragging a confined batch-mate is pinned
  // to the mate's list, which need not be its own.
  it('carries the batch-aware permitted destinations of the root in the payload', () => {
    const rootElement = document.createElement('div');
    const element = document.createElement('article');
    const mate = document.createElement('article');
    mate.setAttribute('data-sortable-lists--item-mobility-value', 'confined');
    const mateDestination = { type: 'sprint', id: '9' };
    const root = fakeRoot(rootElement, {
      ownerDestination: mateDestination,
      prospectiveMembers: () => [element, mate],
    });
    connectedControllerFor(element, { root, mobility: 'free' });
    permitDrag(element, root);

    expect(vi.mocked(draggable).mock.lastCall?.[0].getInitialData?.(draggableArgs(element)))
      .toEqual(expect.objectContaining({ permittedDestinations: [mateDestination] }));
  });

  describe('Stimulus application wiring', () => {
    let ctx:StimulusTestContext;
    let fixture:HTMLElement;

    beforeEach(async () => {
      ctx = await setupStimulusTest({
        controllers: {
          'sortable-lists--item': ItemController,
        },
      });
      fixture = ctx.container;
    });

    afterEach(() => {
      ctx.dispose();
    });

    function renderBacklogsRow(itemId = '123', { boxClasses = '' } = {}) {
      const rowHtml = `
        <li
          class="Box-row"
          data-controller="sortable-lists--item"
          data-test-selector="work-package-${itemId}"
          data-sortable-lists--item-id-value="${itemId}"
          data-sortable-lists--item-type-value="work_package"
        >
          <article
            tabindex="0"
            data-controller="backlogs--work-package"
            data-sortable-lists--item-target="preview handle"
            data-action="click->backlogs--work-package#select"
            data-dragging="source"
            data-drop-position="top"
            data-drop-position-owner="${itemId}"
          >
            <span
              data-controller="nested"
              data-action="click->nested#noop"
              data-backlogs--work-package-target="subject"
            ></span>
          </article>
        </li>
      `;

      fixture.innerHTML = boxClasses ? `<ul class="${boxClasses}">${rowHtml}</ul>` : rowHtml;

      return {
        row: fixture.querySelector<HTMLElement>('.Box-row')!,
        article: fixture.querySelector<HTMLElement>('[data-controller="backlogs--work-package"]')!,
      };
    }

    it('registers the row as both draggable and drop target', async () => {
      const { row } = renderBacklogsRow();

      await ctx.nextFrame();

      expect(vi.mocked(draggable)).toHaveBeenCalledWith(expect.objectContaining({
        element: row,
      }));
      expect(vi.mocked(dropTargetForElements)).toHaveBeenCalledWith(expect.objectContaining({
        element: row,
      }));
    });

    it('starts a drag from the handle target without adding drag ARIA', async () => {
      const { row, article } = renderBacklogsRow();

      await ctx.nextFrame();
      const root = fakeRoot(row);
      ctx.getController<InstanceType<typeof ItemControllerType>>('sortable-lists--item', row).connectRoot(root);

      permitDrag(row, root);
      expect(article.hasAttribute('aria-roledescription')).toBe(false);
      expect(article.hasAttribute('aria-disabled')).toBe(false);
      expect(article.hasAttribute('aria-pressed')).toBe(false);
      expect(article.hasAttribute('role')).toBe(false);
      expect(article.getAttribute('tabindex')).toEqual('0');
      expect(fixture.querySelector('[id^="sortable-lists-drag-handle-instructions"]')).toBeNull();
    });

    it('starts a drag from a handle that a render without a morph replaced', async () => {
      const { row, article } = renderBacklogsRow();
      await ctx.nextFrame();
      ctx.getController<InstanceType<typeof ItemControllerType>>('sortable-lists--item', row).connectRoot(fakeRoot(row));

      const replacement = document.createElement('div');
      replacement.setAttribute('data-sortable-lists--item-target', 'handle');
      article.replaceWith(replacement);
      await ctx.nextFrame();

      vi.spyOn(document, 'elementsFromPoint').mockReturnValue([replacement]);
      expect(vi.mocked(draggable).mock.lastCall?.[0].canDrag?.({
        element: row,
        dragHandle: null,
        input: { clientX: 10, clientY: 10 } as never,
      })).toBe(true);
    });

    it('does not intercept keyboard events on the card handle', async () => {
      const { row, article } = renderBacklogsRow();
      const event = new KeyboardEvent('keydown', {
        bubbles: true,
        cancelable: true,
        key: ' ',
      });

      await ctx.nextFrame();
      article.dispatchEvent(event);

      expect(event.defaultPrevented).toBe(false);
      expect(row.hasAttribute('data-dragging')).toBe(false);
    });

    it('builds the sortable item data for the drag payload', async () => {
      const { article } = renderBacklogsRow();

      await ctx.nextFrame();

      expect(vi.mocked(draggable).mock.lastCall?.[0].getInitialData?.(draggableArgs(article))).toEqual(expect.objectContaining({
        itemId: '123',
        type: 'work_package',
      }));
    });

    it('renders a sanitized copy of the preview target for the native drag preview', async () => {
      const { article } = renderBacklogsRow();
      const nativeSetDragImage = vi.fn();
      const previewContainer = document.createElement('div');

      vi.spyOn(article, 'getBoundingClientRect').mockReturnValue({
        x: 0,
        y: 0,
        top: 0,
        left: 0,
        right: 320,
        bottom: 64,
        width: 320,
        height: 64,
        toJSON: vi.fn(),
      });

      await ctx.nextFrame();

      vi.mocked(draggable).mock.lastCall?.[0].onGenerateDragPreview?.({
        ...dragEventPayload(article),
        nativeSetDragImage,
      });

      expect(setCustomNativeDragPreview).toHaveBeenCalledOnce();

      const previewOptions = vi.mocked(setCustomNativeDragPreview).mock.lastCall?.[0] as {
        render:({ container }:{ container:HTMLElement }) => void;
        nativeSetDragImage:typeof nativeSetDragImage;
      };

      expect(previewOptions.nativeSetDragImage).toBe(nativeSetDragImage);

      previewOptions.render({ container: previewContainer });

      const preview = previewContainer.firstElementChild as HTMLElement;

      expect(preview).not.toBe(article);
      expect(preview.tagName).toEqual('ARTICLE');
      expect(preview.style.width).toEqual('320px');
      expect(preview.hasAttribute('data-preview')).toBe(true);
      expect(preview.hasAttribute('data-controller')).toBe(false);
      expect(preview.hasAttribute('data-sortable-lists--item-target')).toBe(false);
      expect(preview.hasAttribute('data-action')).toBe(false);
      expect(preview.hasAttribute('data-dragging')).toBe(false);
      expect(preview.hasAttribute('data-drop-position')).toBe(false);
      expect(preview.hasAttribute('data-drop-position-owner')).toBe(false);
      expect(preview.hasAttribute('aria-roledescription')).toBe(false);
      expect(preview.hasAttribute('aria-describedby')).toBe(false);
      expect(preview.hasAttribute('aria-disabled')).toBe(false);
      expect(preview.querySelector('[data-controller]')).toBeNull();
      expect(preview.querySelector('[data-action]')).toBeNull();
      expect(preview.querySelector('[data-backlogs--work-package-target]')).toBeNull();
    });

    it('renders no batch badge without a connected root', async () => {
      const { article } = renderBacklogsRow();
      const previewContainer = document.createElement('div');

      vi.spyOn(article, 'getBoundingClientRect').mockReturnValue({
        x: 0, y: 0, top: 0, left: 0, right: 320, bottom: 64, width: 320, height: 64, toJSON: vi.fn(),
      });

      await ctx.nextFrame();

      vi.mocked(draggable).mock.lastCall?.[0].onGenerateDragPreview?.({
        ...dragEventPayload(article),
        nativeSetDragImage: vi.fn(),
      });

      const previewOptions = vi.mocked(setCustomNativeDragPreview).mock.lastCall?.[0] as {
        render:({ container }:{ container:HTMLElement }) => void;
      };
      previewOptions.render({ container: previewContainer });

      expect(previewContainer.querySelector('.op-sortable-lists-drag-preview-batch-badge')).toBeNull();
    });

    it('adds a batch count badge to the preview matching the frozen batch size', async () => {
      const { row, article } = renderBacklogsRow();
      const previewContainer = document.createElement('div');

      vi.spyOn(article, 'getBoundingClientRect').mockReturnValue({
        x: 0, y: 0, top: 0, left: 0, right: 320, bottom: 64, width: 320, height: 64, toJSON: vi.fn(),
      });

      await ctx.nextFrame();

      const controller = ctx.getController<InstanceType<typeof ItemControllerType>>('sortable-lists--item', row);
      const root = fakeRoot(row, {
        frozenMembers: () => ['1', '2', '3'].map((id) => ({ type: 'work_package', id })),
      });
      controller.connectRoot(root);
      permitDrag(row, root);

      vi.mocked(draggable).mock.lastCall?.[0].onGenerateDragPreview?.({
        ...dragEventPayload(article),
        nativeSetDragImage: vi.fn(),
      });

      const previewOptions = vi.mocked(setCustomNativeDragPreview).mock.lastCall?.[0] as {
        render:({ container }:{ container:HTMLElement }) => void;
      };
      previewOptions.render({ container: previewContainer });

      const badge = previewContainer.querySelector('.op-sortable-lists-drag-preview-batch-badge');
      expect(badge?.textContent).toEqual('3');
    });

    describe('where the platform may badge the drag URLs itself', () => {
      const pretendPlatform = usePlatform('macOS');
      const chromium152 = [{ brand: 'Chromium', version: '152' }];

      function mateWithUrl(id:string, url:string|null):HTMLElement {
        const mate = document.createElement('li');
        if (url) {
          mate.setAttribute('data-sortable-lists--item-external-url-value', url);
        }
        mate.setAttribute('data-sortable-lists--item-id-value', id);
        return mate;
      }

      async function renderBatchPreview(
        mateUrls:(string|null)[],
        { urlAfterConnect = false } = {},
      ):Promise<HTMLElement> {
        const { row, article } = renderBacklogsRow();
        const sourceUrl = 'http://example.org/work_packages/123';
        if (!urlAfterConnect) {
          row.setAttribute('data-sortable-lists--item-external-url-value', sourceUrl);
        }
        const previewContainer = document.createElement('div');

        vi.spyOn(article, 'getBoundingClientRect').mockReturnValue({
          x: 0, y: 0, top: 0, left: 0, right: 320, bottom: 64, width: 320, height: 64, toJSON: vi.fn(),
        });

        await ctx.nextFrame();

        if (urlAfterConnect) {
          row.setAttribute('data-sortable-lists--item-external-url-value', sourceUrl);
        }

        const mates = mateUrls.map((url, index) => mateWithUrl(`${124 + index}`, url));
        const controller = ctx.getController<InstanceType<typeof ItemControllerType>>('sortable-lists--item', row);
        const root = fakeRoot(row, {
          prospectiveMembers: () => [row, ...mates],
          frozenMembers: () => ['123', ...mates.map((_, index) => `${124 + index}`)]
            .map((id) => ({ type: 'work_package', id })),
        });
        controller.connectRoot(root);
        permitDrag(row, root);

        const dragArgs = vi.mocked(draggable).mock.lastCall?.[0];
        dragArgs?.getInitialDataForExternal?.(draggableArgs(row));
        dragArgs?.onGenerateDragPreview?.({
          ...dragEventPayload(article),
          nativeSetDragImage: vi.fn(),
        });

        const previewOptions = vi.mocked(setCustomNativeDragPreview).mock.lastCall?.[0] as {
          render:({ container }:{ container:HTMLElement }) => void;
        };
        previewOptions.render({ container: previewContainer });

        return previewContainer;
      }

      it('omits the batch badge when the platform badges the drag URLs itself', async () => {
        pretendPlatform('macOS', chromium152);

        const previewContainer = await renderBatchPreview([
          'http://example.org/work_packages/124',
          'http://example.org/work_packages/125',
        ]);

        expect(previewContainer).toContainElement(previewContainer.querySelector('[data-preview]'));
        expect(within(previewContainer).queryByText('3')).toBeNull();
      });

      it('keeps the batch badge on platforms without a native count', async () => {
        pretendPlatform('Windows', chromium152);

        const previewContainer = await renderBatchPreview([
          'http://example.org/work_packages/124',
          'http://example.org/work_packages/125',
        ]);

        expect(within(previewContainer).getByText('3')).toHaveClass('op-sortable-lists-drag-preview-batch-badge');
      });

      it('keeps the batch badge when not every member carries a URL', async () => {
        pretendPlatform('macOS', chromium152);

        const previewContainer = await renderBatchPreview(['http://example.org/work_packages/124', null]);

        expect(within(previewContainer).getByText('3')).toHaveClass('op-sortable-lists-drag-preview-batch-badge');
      });

      it('keeps the batch badge when the drag supplied no URLs to the platform', async () => {
        pretendPlatform('macOS', chromium152);

        const previewContainer = await renderBatchPreview([
          'http://example.org/work_packages/124',
          'http://example.org/work_packages/125',
        ], { urlAfterConnect: true });

        expect(within(previewContainer).getByText('3')).toHaveClass('op-sortable-lists-drag-preview-batch-badge');
      });
    });

    it('offsets the preview so the pointer keeps its grab position on the card', async () => {
      const { article } = renderBacklogsRow();

      vi.spyOn(article, 'getBoundingClientRect').mockReturnValue({
        x: 100,
        y: 200,
        top: 200,
        left: 100,
        right: 420,
        bottom: 264,
        width: 320,
        height: 64,
        toJSON: vi.fn(),
      });

      await ctx.nextFrame();

      vi.mocked(draggable).mock.lastCall?.[0].onGenerateDragPreview?.({
        ...dragEventPayload(article),
        location: { current: { input: { clientX: 140, clientY: 230 } } } as never,
        nativeSetDragImage: vi.fn(),
      });

      const previewOptions = vi.mocked(setCustomNativeDragPreview).mock.lastCall?.[0] as {
        getOffset:(args:{ container:HTMLElement }) => { x:number; y:number };
      };
      const container = document.createElement('div');

      vi.spyOn(container, 'getBoundingClientRect').mockReturnValue({
        x: 0,
        y: 0,
        top: 0,
        left: 0,
        right: 320,
        bottom: 64,
        width: 320,
        height: 64,
        toJSON: vi.fn(),
      });

      expect(previewOptions.getOffset({ container })).toEqual({ x: 40, y: 30 });
    });

    // A batch preview pads the container's top for the badge overhang,
    // shifting the card down by it, so the grab offset has to shift too.
    // Rendered through the real preview, so the padding measured here is the
    // one renderDragPreview writes.
    it('extends the grab offset by the batch container padding', async () => {
      const { row, article } = renderBacklogsRow();

      vi.spyOn(article, 'getBoundingClientRect').mockReturnValue({
        x: 100,
        y: 200,
        top: 200,
        left: 100,
        right: 420,
        bottom: 264,
        width: 320,
        height: 64,
        toJSON: vi.fn(),
      });

      await ctx.nextFrame();

      const controller = ctx.getController<InstanceType<typeof ItemControllerType>>('sortable-lists--item', row);
      const root = fakeRoot(row, {
        frozenMembers: () => ['1', '2', '3'].map((id) => ({ type: 'work_package', id })),
      });
      controller.connectRoot(root);
      permitDrag(row, root);

      vi.mocked(draggable).mock.lastCall?.[0].onGenerateDragPreview?.({
        ...dragEventPayload(article),
        location: { current: { input: { clientX: 140, clientY: 230 } } } as never,
        nativeSetDragImage: vi.fn(),
      });

      const previewOptions = vi.mocked(setCustomNativeDragPreview).mock.lastCall?.[0] as {
        render:({ container }:{ container:HTMLElement }) => void;
        getOffset:(args:{ container:HTMLElement }) => { x:number; y:number };
      };
      const container = document.createElement('div');
      // getComputedStyle resolves empty on a detached element.
      document.body.appendChild(container);
      // The overhang the preview pads with comes from drag_and_drop.sass,
      // which no spec loads, so the token is declared here to resolve.
      container.style.setProperty('--op-drag-badge-overhang', '8px');

      vi.spyOn(container, 'getBoundingClientRect').mockReturnValue({
        x: 0,
        y: 0,
        top: 0,
        left: 0,
        right: 336,
        bottom: 88,
        width: 336,
        height: 88,
        toJSON: vi.fn(),
      });

      try {
        previewOptions.render({ container });

        expect(previewOptions.getOffset({ container })).toEqual({ x: 40, y: 38 });
        const badge = within(container).getByText('3');
        expect(badge).toHaveAttribute('data-cursor-anchored');
        expect(badge.style.getPropertyValue('--op-drag-badge-x')).toEqual('40px');
        expect(badge.style.getPropertyValue('--op-drag-badge-y')).toEqual('30px');
      } finally {
        container.remove();
      }
    });

    function generatePreview(article:HTMLElement):HTMLElement {
      const previewContainer = document.createElement('div');

      vi.mocked(draggable).mock.lastCall?.[0].onGenerateDragPreview?.({
        ...dragEventPayload(article),
        nativeSetDragImage: vi.fn(),
      });

      const previewOptions = vi.mocked(setCustomNativeDragPreview).mock.lastCall?.[0] as {
        render:({ container }:{ container:HTMLElement }) => void;
      };

      previewOptions.render({ container: previewContainer });

      return previewContainer;
    }

    it('copies the Box density variant class onto the preview container', async () => {
      const { article } = renderBacklogsRow('123', { boxClasses: 'Box Box--condensed' });

      await ctx.nextFrame();

      const container = generatePreview(article);

      expect(container.classList.contains('Box--condensed')).toBe(true);
      expect(container.classList.contains('Box--spacious')).toBe(false);
    });

    it('does not add density variant classes for a default-density Box', async () => {
      const { article } = renderBacklogsRow('123', { boxClasses: 'Box' });

      await ctx.nextFrame();

      const container = generatePreview(article);

      expect(container.classList.contains('Box--condensed')).toBe(false);
      expect(container.classList.contains('Box--spacious')).toBe(false);
    });
  });

  describe('move menu', () => {
    let menuCtx:StimulusTestContext|undefined;

    afterEach(() => {
      menuCtx?.dispose();
      menuCtx = undefined;
    });

    // Mounts the element through Stimulus (the same setupStimulusTest harness
    // the file's other wiring tests use), so targets/actions/elements wire the
    // way they do in production rather than being newed up directly.
    async function mountItemController(el:HTMLElement):Promise<InstanceType<typeof ItemControllerType>> {
      menuCtx = await setupStimulusTest({
        controllers: {
          'sortable-lists--item': ItemController,
        },
      });
      menuCtx.container.appendChild(el);
      await menuCtx.nextFrame();

      return menuCtx.getController<InstanceType<typeof ItemControllerType>>('sortable-lists--item', el);
    }

    // Builds an item element containing a fake <action-menu> whose four move
    // items are <li> targets (direction + move action on the li). The menu
    // stub exposes the Primer item-state API the controller calls;
    // isItemDisabled is driven by a live class check so the click-guard test
    // is realistic.
    interface FakeActionMenu {
      enableItem:ReturnType<typeof vi.fn>;
      disableItem:ReturnType<typeof vi.fn>;
      showItem:ReturnType<typeof vi.fn>;
      hideItem:ReturnType<typeof vi.fn>;
      isItemDisabled:ReturnType<typeof vi.fn>;
      isItemHidden:ReturnType<typeof vi.fn>;
    }

    // The refresh is coalesced into one microtask per menu fragment.
    async function refreshMoveItems(controller:{ moveItemTargetConnected():void }):Promise<void> {
      controller.moveItemTargetConnected();
      await Promise.resolve();
    }

    function renderItemWithMenu(idNumber:number, withDivider = false):{ el:HTMLElement; menu:FakeActionMenu } {
      const el = document.createElement('div');
      el.dataset.controller = 'sortable-lists--item';
      el.setAttribute('data-sortable-lists--item-id-value', String(idNumber));
      el.setAttribute('data-sortable-lists--item-type-value', 'work_package');

      const menuElement = document.createElement('action-menu');
      // The divider opens the move group, so everything below it is what
      // decides whether it still separates anything.
      menuElement.innerHTML = (withDivider ? '<li data-sortable-lists--item-target="moveDivider"></li>' : '')
        + ['top', 'up', 'down', 'bottom'].map((direction) => (
          `<li class="ActionListItem" data-sortable-lists--item-target="moveItem" data-sortable-lists--item-direction-param="${direction}"`
          + ' data-action="click->sortable-lists--item#move"><button></button></li>'
        )).join('');
      const parent = document.createElement('li');
      parent.classList.add('ActionListItem');
      parent.setAttribute('data-sortable-lists--item-target', 'moveMenu');
      menuElement.appendChild(parent);
      el.appendChild(menuElement);

      const menu:FakeActionMenu = {
        enableItem: vi.fn((li:Element|null) => li?.classList.remove('ActionListItem--disabled')),
        disableItem: vi.fn((li:Element|null) => li?.classList.add('ActionListItem--disabled')),
        // Primer's own implementations, so the hidden attribute the divider
        // check reads is as real here as the disabled class above.
        showItem: vi.fn((li:Element|null) => li?.removeAttribute('hidden')),
        hideItem: vi.fn((li:Element|null) => li?.setAttribute('hidden', 'hidden')),
        isItemDisabled: vi.fn((li:Element|null) => !!li?.classList.contains('ActionListItem--disabled')),
        isItemHidden: vi.fn((li:Element|null) => !!li?.hasAttribute('hidden')),
      };
      Object.assign(menuElement, menu);

      return { el, menu };
    }

    const liFor = (el:HTMLElement, direction:string) => el.querySelector<HTMLElement>(`li[data-sortable-lists--item-direction-param="${direction}"]`)!;
    // Availability defaults to the first/last extremes so the position-driven
    // specs read naturally; individual tests can override the map to exercise
    // the marker-aware (truncated list) wiring.
    const availabilityFromPosition = (position:{ isFirst:boolean; isLast:boolean }) => ({
      top: !position.isFirst,
      up: !position.isFirst,
      down: !position.isLast,
      bottom: !position.isLast,
    });
    const stubRoot = (
      el:HTMLElement,
      position:{ isFirst:boolean; isLast:boolean },
      moveInDirection = vi.fn(),
      availability = availabilityFromPosition(position),
      scope:HTMLElement[] = [el],
    ) => ({
      element: el,
      busy: false,
      moveAvailability: () => availability,
      actionScopeFor: ():ActionScope => ({ kind: 'batch', items: scope }),
      moveInDirection,
    } as unknown as SortableListsRoot);

    it('hides up/top for a first item and shows the rest', async () => {
      const { el, menu } = renderItemWithMenu(1);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: true, isLast: false }));
      await refreshMoveItems(controller);

      expect(menu.hideItem).toHaveBeenCalledWith(liFor(el, 'top'));
      expect(menu.hideItem).toHaveBeenCalledWith(liFor(el, 'up'));
      expect(menu.showItem).toHaveBeenCalledWith(liFor(el, 'down'));
      expect(menu.showItem).toHaveBeenCalledWith(liFor(el, 'bottom'));
    });

    it('hides a mid-list direction the root reports unavailable (truncation gap)', async () => {
      const { el, menu } = renderItemWithMenu(1);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      // Not an extreme (neither first nor last), but the root deems "down"
      // unavailable because it would cross a hidden block.
      const gappedAvailability = { top: true, up: true, down: false, bottom: true };
      controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), gappedAvailability));
      await refreshMoveItems(controller);

      expect(menu.hideItem).toHaveBeenCalledWith(liFor(el, 'down'));
      expect(menu.showItem).toHaveBeenCalledWith(liFor(el, 'up'));
    });

    it('disables unavailable items instead of hiding them when hideUnavailable is off', async () => {
      const { el, menu } = renderItemWithMenu(1);
      el.setAttribute('data-sortable-lists--item-hide-unavailable-value', 'false');
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: true, isLast: false }));
      await refreshMoveItems(controller);

      expect(menu.disableItem).toHaveBeenCalledWith(liFor(el, 'top'));
      expect(menu.disableItem).toHaveBeenCalledWith(liFor(el, 'up'));
      expect(menu.enableItem).toHaveBeenCalledWith(liFor(el, 'down'));
      expect(menu.enableItem).toHaveBeenCalledWith(liFor(el, 'bottom'));
      expect(menu.hideItem).not.toHaveBeenCalled();
      expect(menu.showItem).not.toHaveBeenCalled();
    });

    it('hides the parent submenu when nothing is available (single item)', async () => {
      const { el, menu } = renderItemWithMenu(1);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: true, isLast: true }));
      await refreshMoveItems(controller);

      const parent = el.querySelector<HTMLElement>('li[data-sortable-lists--item-target="moveMenu"]')!;
      expect(menu.hideItem).toHaveBeenCalledWith(parent);
    });

    // Regression: the divider is rendered server-side from a permission check
    // alone, so an item with nowhere to move used to be left with a separator
    // and nothing below it.
    it('hides the divider when nothing below it is left visible', async () => {
      const { el } = renderItemWithMenu(1, true);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: true, isLast: true }));
      await refreshMoveItems(controller);

      const divider = el.querySelector<HTMLElement>('li[data-sortable-lists--item-target="moveDivider"]')!;
      expect(divider.hasAttribute('hidden')).toBe(true);
    });

    it('hides the singular divider with a trailing submenu overlay but no visible ActionList item', async () => {
      const { el } = renderItemWithMenu(1, true);
      const menu = el.querySelector('action-menu')!;
      const list = document.createElement('ul');
      list.setAttribute('role', 'menu');
      list.append(...menu.children);
      list.append(document.createElement('anchored-position'));
      menu.append(list);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: true, isLast: true }));
      await refreshMoveItems(controller);

      expect(el.querySelector('[data-sortable-lists--item-target="moveDivider"]')).toHaveAttribute('hidden');
    });

    it('refreshes only when its primary overlay opens, not for tooltip or submenu toggles', async () => {
      const { el } = renderItemWithMenu(2);
      const menu = el.querySelector('action-menu')!;
      const primary = document.createElement('anchored-position');
      primary.append(...menu.children);
      menu.append(primary);
      Object.defineProperty(menu, 'popoverElement', { value: primary });
      const submenu = document.createElement('anchored-position');
      primary.append(submenu);
      const tooltip = document.createElement('tool-tip');
      menu.append(tooltip);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      const root = stubRoot(el, { isFirst: false, isLast: false });
      const availability = vi.spyOn(root, 'moveAvailability');
      controller.connectRoot(root);
      availability.mockClear();
      const open = () => Object.assign(new Event('toggle'), { newState: 'open' });

      tooltip.dispatchEvent(open());
      submenu.dispatchEvent(open());
      expect(availability).not.toHaveBeenCalled();
      primary.dispatchEvent(open());
      expect(availability).toHaveBeenCalledOnce();
      primary.dispatchEvent(Object.assign(new Event('toggle'), { newState: 'closed' }));
      expect(availability).toHaveBeenCalledOnce();
    });

    it('refreshes move availability once when a deferred menu brings four move items', async () => {
      const { el } = renderItemWithMenu(1);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      const root = stubRoot(el, { isFirst: false, isLast: false });
      controller.connectRoot(root);
      await Promise.resolve();
      const availability = vi.spyOn(root, 'moveAvailability');

      controller.moveItemTargetConnected();
      controller.moveItemTargetConnected();
      controller.moveItemTargetConnected();
      controller.moveItemTargetConnected();
      await Promise.resolve();

      expect(availability).toHaveBeenCalledOnce();
    });

    it('keeps the divider while something below it is still visible', async () => {
      const { el } = renderItemWithMenu(1, true);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: true, isLast: false }));
      await refreshMoveItems(controller);

      const divider = el.querySelector<HTMLElement>('li[data-sortable-lists--item-target="moveDivider"]')!;
      expect(divider.hasAttribute('hidden')).toBe(false);
    });

    // A divider has no `.ActionListContent`, so routing it through
    // `disableItem` would throw — and in this mode the group stays visible
    // anyway, only disabled.
    it('leaves the divider alone when hideUnavailable is off', async () => {
      const { el } = renderItemWithMenu(1, true);
      el.setAttribute('data-sortable-lists--item-hide-unavailable-value', 'false');
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: true, isLast: true }));
      await refreshMoveItems(controller);

      const divider = el.querySelector<HTMLElement>('li[data-sortable-lists--item-target="moveDivider"]')!;
      expect(divider.hasAttribute('hidden')).toBe(false);
    });

    describe('for a multi-card block', () => {
      const unavailable = {
        top: false, up: false, down: false, bottom: false,
      };
      const moveMenuOf = (el:HTMLElement) => el.querySelector<HTMLElement>('li[data-sortable-lists--item-target="moveMenu"]')!;
      const dividerOf = (el:HTMLElement) => el.querySelector<HTMLElement>('li[data-sortable-lists--item-target="moveDivider"]')!;

      // Primer renders the directions inside the submenu, so the submenu is
      // the divider's only sibling once no destination is offered.
      function nestDirectionsInSubmenu(el:HTMLElement):void {
        const submenu = document.createElement('ul');
        submenu.append(...el.querySelectorAll('li[data-sortable-lists--item-target="moveItem"]'));
        moveMenuOf(el).appendChild(submenu);
      }

      async function mountDisabling(el:HTMLElement) {
        el.setAttribute('data-sortable-lists--item-hide-unavailable-value', 'false');
        document.body.appendChild(el);
        return mountItemController(el);
      }

      it('hides Move to position for a blocked same-list batch', async () => {
        const { el, menu } = renderItemWithMenu(1, true);
        nestDirectionsInSubmenu(el);
        const controller = await mountDisabling(el);
        const other = document.createElement('li');
        controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), unavailable, [el, other]));
        await refreshMoveItems(controller);

        expect(moveMenuOf(el)).toHaveAttribute('hidden');
        expect(menu.disableItem).not.toHaveBeenCalledWith(moveMenuOf(el));
        expect(dividerOf(el)).toHaveAttribute('hidden');
      });

      it('shows Move to position again once the block can move', async () => {
        const { el, menu } = renderItemWithMenu(1, true);
        nestDirectionsInSubmenu(el);
        const controller = await mountDisabling(el);
        const availability = { ...unavailable };
        controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), availability, [el, document.createElement('li')]));
        await refreshMoveItems(controller);

        Object.assign(availability, { up: true });
        await refreshMoveItems(controller);

        expect(moveMenuOf(el)).not.toHaveAttribute('hidden');
        expect(menu.enableItem).toHaveBeenCalledWith(moveMenuOf(el));
        expect(menu.enableItem).toHaveBeenCalledWith(liFor(el, 'up'));
        expect(menu.disableItem).toHaveBeenCalledWith(liFor(el, 'down'));
        expect(dividerOf(el)).not.toHaveAttribute('hidden');
      });

      it('keeps single-card availability unchanged', async () => {
        const { el, menu } = renderItemWithMenu(1, true);
        nestDirectionsInSubmenu(el);
        const controller = await mountDisabling(el);
        controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), unavailable));
        await refreshMoveItems(controller);

        expect(menu.disableItem).toHaveBeenCalledWith(moveMenuOf(el));
        expect(moveMenuOf(el)).not.toHaveAttribute('hidden');
        expect(dividerOf(el)).not.toHaveAttribute('hidden');
      });

      // A batch menu whose only action is Move to position carries the
      // explanation hidden, so it never opens empty.
      describe('with an explanation item', () => {
        const explanationOf = (el:HTMLElement) => el.querySelector<HTMLElement>('li[data-sortable-lists--item-target="moveUnavailable"]')!;

        function renderBatchMenuWithExplanation():{ el:HTMLElement; list:HTMLElement } {
          const { el } = renderItemWithMenu(1);
          nestDirectionsInSubmenu(el);
          const list = document.createElement('ul');
          list.setAttribute('role', 'menu');
          const li = document.createElement('li');
          li.setAttribute('data-sortable-lists--item-target', 'moveUnavailable');
          li.setAttribute('hidden', '');
          li.innerHTML = '<button role="menuitem" aria-disabled="true">No actions available for the selected work packages.</button>';
          list.append(li);
          el.querySelector('action-menu')!.prepend(list);
          document.body.appendChild(el);
          return { el, list };
        }

        it('swaps Move to position for the explanation when a batch block cannot move', async () => {
          const { el } = renderBatchMenuWithExplanation();
          const controller = await mountItemController(el);
          controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), unavailable, [el, document.createElement('li')]));
          await refreshMoveItems(controller);

          expect(moveMenuOf(el)).toHaveAttribute('hidden');
          expect(explanationOf(el)).not.toHaveAttribute('hidden');
          expect(within(el).getByRole('menuitem', { name: 'No actions available for the selected work packages.' })).toBeVisible();
        });

        it('moves focus to the explanation when the focused submenu is hidden', async () => {
          const { el, list } = renderBatchMenuWithExplanation();
          const moveMenu = moveMenuOf(el);
          moveMenu.insertAdjacentHTML('afterbegin', '<button role="menuitem">Move to position</button>');
          list.append(moveMenu);
          const controller = await mountItemController(el);
          controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), unavailable, [el, document.createElement('li')]));
          within(list).getByRole('menuitem', { name: 'Move to position' }).focus();

          await refreshMoveItems(controller);

          expect(moveMenu).toHaveAttribute('hidden');
          expect(within(explanationOf(el)).getByRole('menuitem')).toHaveFocus();
        });

        it('moves focus to Move to position before hiding the focused explanation', async () => {
          const { el, list } = renderBatchMenuWithExplanation();
          const moveMenu = moveMenuOf(el);
          moveMenu.insertAdjacentHTML('afterbegin', '<button role="menuitem">Move to position</button>');
          list.append(moveMenu);
          const controller = await mountItemController(el);
          const availability = { ...unavailable };
          controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), availability, [el, document.createElement('li')]));
          await refreshMoveItems(controller);
          within(explanationOf(el)).getByRole('menuitem').focus();

          Object.assign(availability, { down: true });
          await refreshMoveItems(controller);

          expect(explanationOf(el)).toHaveAttribute('hidden');
          expect(within(list).getByRole('menuitem', { name: 'Move to position' })).toHaveFocus();
        });

        it('moves focus to another action when the focused submenu is hidden and nothing explains it', async () => {
          const { el, list } = renderBatchMenuWithExplanation();
          explanationOf(el).remove();
          list.insertAdjacentHTML('afterbegin', '<li><form><button role="menuitem">Move to sprint</button></form></li>');
          const moveMenu = moveMenuOf(el);
          moveMenu.insertAdjacentHTML('afterbegin', '<button role="menuitem">Move to position</button>');
          list.append(moveMenu);
          const controller = await mountItemController(el);
          controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), unavailable, [el, document.createElement('li')]));
          within(list).getByRole('menuitem', { name: 'Move to position' }).focus();

          await refreshMoveItems(controller);

          expect(moveMenu).toHaveAttribute('hidden');
          expect(within(list).getByRole('menuitem', { name: 'Move to sprint' })).toHaveFocus();
        });

        it('hides the explanation again once the block can move', async () => {
          const { el } = renderBatchMenuWithExplanation();
          const controller = await mountItemController(el);
          const availability = { ...unavailable };
          controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), availability, [el, document.createElement('li')]));
          await refreshMoveItems(controller);

          Object.assign(availability, { down: true });
          await refreshMoveItems(controller);

          expect(moveMenuOf(el)).not.toHaveAttribute('hidden');
          expect(explanationOf(el)).toHaveAttribute('hidden');
        });

        it('keeps the explanation hidden for a contiguous block', async () => {
          const { el } = renderBatchMenuWithExplanation();
          const controller = await mountItemController(el);
          controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), undefined, [el, document.createElement('li')]));
          await refreshMoveItems(controller);

          expect(moveMenuOf(el)).not.toHaveAttribute('hidden');
          expect(explanationOf(el)).toHaveAttribute('hidden');
        });

        it('leaves a list without an explanation item as before', async () => {
          const { el, menu } = renderItemWithMenu(1);
          nestDirectionsInSubmenu(el);
          document.body.appendChild(el);
          const controller = await mountItemController(el);
          controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, vi.fn(), unavailable, [el, document.createElement('li')]));
          await refreshMoveItems(controller);

          expect(moveMenuOf(el)).toHaveAttribute('hidden');
          expect(menu.showItem).not.toHaveBeenCalled();
        });
      });

      // Above the batch cap the server renders every position item disabled
      // and marks it locked; direction gating must not revive it.
      describe('above the batch cap', () => {
        function lockAsServerDisabled(el:HTMLElement):void {
          [moveMenuOf(el), ...el.querySelectorAll<HTMLElement>('li[data-sortable-lists--item-target="moveItem"]')]
            .forEach((li) => {
              li.classList.add('ActionListItem--disabled');
              li.setAttribute('data-sortable-lists-locked', '');
            });
        }

        const someAvailable = {
          top: false, up: false, down: true, bottom: true,
        };

        it.each([
          { mode: 'hiding', hideUnavailable: 'true' },
          { mode: 'disabling', hideUnavailable: 'false' },
        ])('keeps server-disabled position items disabled and visible when $mode', async ({ hideUnavailable }) => {
          const { el } = renderItemWithMenu(1);
          nestDirectionsInSubmenu(el);
          lockAsServerDisabled(el);
          el.setAttribute('data-sortable-lists--item-hide-unavailable-value', hideUnavailable);
          document.body.appendChild(el);
          const controller = await mountItemController(el);
          const moveInDirection = vi.fn();
          controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, moveInDirection, someAvailable, [el, document.createElement('li')]));
          await refreshMoveItems(controller);

          for (const li of [moveMenuOf(el), ...['top', 'up', 'down', 'bottom'].map((direction) => liFor(el, direction))]) {
            expect(li).toHaveClass('ActionListItem--disabled');
            expect(li).not.toHaveAttribute('hidden');
          }

          fireEvent.click(within(liFor(el, 'down')).getByRole('button'));
          expect(moveInDirection).not.toHaveBeenCalled();
        });
      });
    });

    // The menu is loaded for the settled scope, so its position items
    // connect after the root is already in place.
    it('gates the position items a deferred menu fragment connects', async () => {
      const { el, menu } = renderItemWithMenu(1);
      const moveItems = [...el.querySelectorAll('li[data-sortable-lists--item-target="moveItem"]')];
      moveItems.forEach((item) => item.remove());
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: true, isLast: false }));

      el.querySelector('action-menu')!.prepend(...moveItems);
      await menuCtx!.nextFrame();

      expect(menu.hideItem).toHaveBeenCalledWith(liFor(el, 'top'));
      expect(menu.hideItem).toHaveBeenCalledWith(liFor(el, 'up'));
      expect(menu.showItem).toHaveBeenCalledWith(liFor(el, 'down'));
    });

    it('delegates an enabled click to the root and no-ops a disabled one', async () => {
      const { el } = renderItemWithMenu(2);
      document.body.appendChild(el);
      const moveInDirection = vi.fn();
      const controller = await mountItemController(el);
      controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, moveInDirection));
      await refreshMoveItems(controller);

      liFor(el, 'down').click();
      expect(moveInDirection).toHaveBeenCalledWith(el, 'down', null);

      liFor(el, 'up').classList.add('ActionListItem--disabled'); // menu.isItemDisabled now returns true for it
      moveInDirection.mockClear();
      liFor(el, 'up').click();
      expect(moveInDirection).not.toHaveBeenCalled();
    });

    it('passes the primary scope owner when activating a positional submenu item', async () => {
      const { el } = renderItemWithMenu(2);
      const menu = el.querySelector('action-menu')!;
      const scopeOwner = document.createElement('ul');
      scopeOwner.setAttribute('data-sortable-lists-scope-count', '1');
      scopeOwner.setAttribute('data-sortable-lists-scope-ids', '["2"]');
      const submenu = document.createElement('ul');
      submenu.append(...menu.children);
      scopeOwner.append(submenu);
      menu.append(scopeOwner);
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      const moveInDirection = vi.fn();
      controller.connectRoot(stubRoot(el, { isFirst: false, isLast: false }, moveInDirection));
      await refreshMoveItems(controller);

      liFor(el, 'down').click();

      expect(moveInDirection).toHaveBeenCalledWith(el, 'down', scopeOwner);
    });

    function appendDestinationItem(el:HTMLElement):{ li:HTMLElement; form:HTMLFormElement } {
      const li = document.createElement('li');
      li.setAttribute('data-action', 'click->sortable-lists--item#moveToDestination:prevent');
      li.innerHTML = `
        <form action="/collection/move" method="post">
          <input type="hidden" name="ids[]" value="7">
          <input type="hidden" name="ids[]" value="3">
          <button type="submit">Move to inbox</button>
        </form>
      `;
      el.querySelector('action-menu')!.appendChild(li);
      return { li, form: li.querySelector('form')! };
    }

    it('hands the rendered destination form to the root without submitting it', async () => {
      const { el } = renderItemWithMenu(2);
      const { li, form } = appendDestinationItem(el);
      document.body.appendChild(el);
      const moveToDestination = vi.fn();
      const submit = vi.fn((event:Event) => event.preventDefault());
      form.addEventListener('submit', submit);
      const controller = await mountItemController(el);
      controller.connectRoot({ element: el, busy: false, moveToDestination } as unknown as SortableListsRoot);

      fireEvent.click(within(li).getByRole('button', { name: 'Move to inbox' }));

      expect(moveToDestination).toHaveBeenCalledExactlyOnceWith(form);
      expect(submit).not.toHaveBeenCalled();
    });

    it('ignores a disabled destination item', async () => {
      const { el } = renderItemWithMenu(2);
      const { li } = appendDestinationItem(el);
      li.classList.add('ActionListItem--disabled');
      document.body.appendChild(el);
      const moveToDestination = vi.fn();
      const controller = await mountItemController(el);
      controller.connectRoot({ element: el, busy: false, moveToDestination } as unknown as SortableListsRoot);

      fireEvent.click(within(li).getByRole('button', { name: 'Move to inbox' }));

      expect(moveToDestination).not.toHaveBeenCalled();
    });

    ['move', 'moveToDestination'].forEach((command) => {
      ['hidden', 'disabled', 'missing menu', 'non-element target'].forEach((state) => {
        it(`${command} refuses ${state} activation`, async () => {
          const { el } = renderItemWithMenu(2);
          const { li } = appendDestinationItem(el);
          document.body.appendChild(el);
          const controller = await mountItemController(el);
          const moveInDirection = vi.fn();
          const moveToDestination = vi.fn();
          controller.connectRoot({ ...stubRoot(el, { isFirst: false, isLast: false }, moveInDirection), moveToDestination });
          if (state === 'hidden') li.hidden = true;
          if (state === 'disabled') li.classList.add('ActionListItem--disabled');
          if (state === 'missing menu') {
            el.querySelector('action-menu')!.remove();
            await new Promise<void>((resolve) => setTimeout(resolve));
          }
          const event = Object.assign(new Event('click'), { params: { direction: 'down' } });
          Object.defineProperty(event, 'currentTarget', { value: state === 'non-element target' ? document : li });

          if (command === 'move') controller.move(event);
          else controller.moveToDestination(event);

          expect(moveInDirection).not.toHaveBeenCalled();
          expect(moveToDestination).not.toHaveBeenCalled();
        });
      });
    });

    it('does nothing when there is no action-menu (drag-only consumer)', async () => {
      const el = document.createElement('div');
      el.dataset.controller = 'sortable-lists--item';
      el.setAttribute('data-sortable-lists--item-id-value', '1');
      el.setAttribute('data-sortable-lists--item-type-value', 'work_package');
      document.body.appendChild(el);
      const controller = await mountItemController(el);
      const moveInDirection = vi.fn();

      // No moveItem targets and no <action-menu>: the availability refresh
      // must no-op, not throw.
      expect(() => {
        controller.connectRoot(stubRoot(el, { isFirst: true, isLast: true }, moveInDirection));
        // @ts-expect-error exercising the guard directly
        controller.refreshMoveMenuAvailability?.();
      }).not.toThrow();

      // move() must also no-op rather than throw: there is no menu to read
      // isItemDisabled/isItemHidden from, and no move should reach the root.
      const moveEvent:ActionEvent = Object.assign(new Event('click'), { params: {} });
      Object.defineProperty(moveEvent, 'currentTarget', { value: el });

      expect(() => controller.move(moveEvent)).not.toThrow();
      expect(moveInDirection).not.toHaveBeenCalled();
    });
  });

  describe('movability and focus', () => {
    let ctx:StimulusTestContext;

    afterEach(() => {
      ctx?.dispose();
    });

    // Mounts a minimal item row through the real Stimulus lifecycle, so
    // mobility and the focus target come from real value/target wiring.
    // Omitting `mobility` renders no attribute at all, exercising the free
    // default; the root's tabindex stands in for a consumer that makes the
    // row itself focusable.
    async function renderItem(
      { mobility, withFocusTarget = false, rootDragDisabled }:{
        mobility?:string;
        withFocusTarget?:boolean;
        rootDragDisabled?:boolean;
      } = {},
    ):Promise<HTMLElement> {
      ctx = await setupStimulusTest({
        controllers: {
          'sortable-lists--item': ItemController,
        },
      });

      const mobilityAttr = mobility === undefined ? '' : ` data-sortable-lists--item-mobility-value="${mobility}"`;
      const focusTargetHtml = withFocusTarget
        ? '<button type="button" data-sortable-lists--item-target="focus">Focus me</button>'
        : '';

      const item = `
        <li
          tabindex="0"
          data-controller="sortable-lists--item"
          data-sortable-lists--item-id-value="1"
          data-sortable-lists--item-type-value="work_package"${mobilityAttr}
        >${focusTargetHtml}</li>
      `;
      await ctx.mount(rootDragDisabled === undefined
        ? item
        : `<ul data-controller="sortable-lists"${rootDragDisabled ? ' data-sortable-lists-drag-disabled' : ''}>${item}</ul>`);

      return ctx.container.querySelector<HTMLElement>('[data-controller="sortable-lists--item"]')!;
    }

    function controllerFor(element:HTMLElement) {
      return ctx.getController<InstanceType<typeof ItemControllerType>>('sortable-lists--item', element);
    }

    it('registers a draggable when the item takes part in ordering', async () => {
      const item = await renderItem({ mobility: 'free' });

      expect(item.hasAttribute('draggable')).toBe(true);
    });

    it('does not register a draggable when the item is fixed', async () => {
      const item = await renderItem({ mobility: 'fixed' });

      expect(item.hasAttribute('draggable')).toBe(false);
    });

    // A fixed row is still an ordered participant: it anchors drops for its
    // orderable neighbors, so its drop target must stay registered.
    it('still registers a drop target when the item is fixed', async () => {
      const item = await renderItem({ mobility: 'fixed' });

      expect(item.hasAttribute('data-drop-target-for-element')).toBe(true);
    });

    it('does not register a draggable when its root disables dragging', async () => {
      const item = await renderItem({ mobility: 'free', rootDragDisabled: true });

      expect(item).not.toHaveAttribute('draggable');
    });

    it('registers a draggable when its root leaves dragging enabled', async () => {
      const item = await renderItem({ mobility: 'free', rootDragDisabled: false });

      expect(item).toHaveAttribute('draggable');
    });

    it('treats a missing mobility attribute as free', async () => {
      const item = await renderItem({});

      expect(item.hasAttribute('draggable')).toBe(true);
    });

    it('focuses its focus target', async () => {
      const item = await renderItem({ mobility: 'free', withFocusTarget: true });
      const controller = controllerFor(item);

      controller.focusItem();

      expect(document.activeElement).toBe(item.querySelector('[data-sortable-lists--item-target~="focus"]'));
    });

    it('focuses itself when it has no focus target', async () => {
      const item = await renderItem({ mobility: 'free' });
      const controller = controllerFor(item);

      controller.focusItem();

      expect(document.activeElement).toBe(item);
    });

    // Pragmatic dispatches onDragStart a frame after the preview; the root's
    // monitor starts the session then, so an item controller replaced in
    // between cannot strand the batch. The item itself marks nothing.
    it('leaves drag-start marking to the root while a session exists', async () => {
      const item = await renderItem({ mobility: 'free' });
      const controller = controllerFor(item);
      const root = fakeRoot(item);

      controller.connectRoot(root);
      const session = permitDrag(item, root);

      vi.mocked(draggable).mock.lastCall?.[0].onDragStart?.(dragEventPayload(item));

      expect(session.phase).toBe('prospective');
      expect(item).not.toHaveAttribute('data-dragging');
    });

    // canDrag refuses every drag without a root, so the item's own marking
    // only ever runs when the root went away after permitting the drag.
    it('marks and clears itself when the root disconnected after canDrag', async () => {
      const item = await renderItem({ mobility: 'free' });
      const controller = controllerFor(item);
      const root = fakeRoot(item);
      controller.connectRoot(root);
      permitDrag(item, root);

      controller.disconnectRoot();
      vi.mocked(draggable).mock.lastCall?.[0].onDragStart?.(dragEventPayload(item));
      expect(item).toHaveAttribute('data-dragging', 'source');

      vi.mocked(draggable).mock.lastCall?.[0].onDrop?.(dragEventPayload(item));
      expect(item).not.toHaveAttribute('data-dragging');
    });

    it('leaves a mark the root set alone on drop while the session lives', async () => {
      const item = await renderItem({ mobility: 'free' });
      const controller = controllerFor(item);
      const root = fakeRoot(item);
      controller.connectRoot(root);
      permitDrag(item, root);
      item.setAttribute('data-dragging', 'source');

      vi.mocked(draggable).mock.lastCall?.[0].onDrop?.(dragEventPayload(item));

      expect(item).toHaveAttribute('data-dragging', 'source');
    });

    // Pragmatic invokes onGenerateDragPreview before onDragStart, so the
    // batch has to be frozen by preview time. Proven on an item with no
    // preview target, which catches a call made past the preview guard.
    it('freezes the batch at the top of onGenerateDragPreview, before the preview renders', async () => {
      const item = await renderItem({ mobility: 'free' });
      const controller = controllerFor(item);
      const root = fakeRoot(item);

      controller.connectRoot(root);
      const session = permitDrag(item, root);

      vi.mocked(draggable).mock.lastCall?.[0].onGenerateDragPreview?.({
        ...dragEventPayload(item),
        nativeSetDragImage: vi.fn(),
      });

      expect(root.beginDrag).toHaveBeenCalledWith(item);
      expect(session.phase).toBe('frozen');
    });
  });
});
