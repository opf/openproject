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

import '@openproject/primer-view-components/app/components/primer/alpha/action_menu/action_menu_element.js';
import '@openproject/primer-view-components/app/components/primer/alpha/tool_tip.js';
import { ChangeDetectionStrategy, Component, signal } from '@angular/core';
import { ComponentFixture, TestBed } from '@angular/core/testing';
import { By } from '@angular/platform-browser';
import { fireEvent, screen, waitFor, within } from '@testing-library/dom';
import { page, userEvent } from 'vitest/browser';
import { settlePopover } from 'core-common/testing/timing';
import { OpContextMenuCloseReason, OpContextMenuItem } from 'core-app/shared/components/op-context-menu/op-context-menu.types';
import { OpTooltipDirective } from 'core-app/shared/components/primer/tooltip.directive';
import { OpActionMenuComponent } from './op-action-menu.component';
import type { ActionMenuElement } from '@openproject/primer-view-components/app/components/primer/alpha/action_menu/action_menu_element';
import { OpActionMenuTriggerDirective } from './op-action-menu-trigger.directive';
import {
  ChevronDownIconComponent,
  LockIconComponent,
  MoveToTopIconComponent,
  OpArrowInIconComponent,
} from '@openproject/octicons-angular';

describe('OpActionMenuComponent', () => {
  let fixture:ComponentFixture<OpActionMenuComponent>;
  let clicked:string[];

  const items = ():OpContextMenuItem[] => [
    { linkText: 'Open', icon: 'icon-view-split', onClick: () => { clicked.push('open'); return true; } },
    { linkText: 'Copy', disabled: true, onClick: () => { clicked.push('copy'); return true; } },
    { linkText: 'Link', href: '/x', class: 'detailsViewMenuItem', onClick: () => false },
    { linkText: 'Plain', onClick: () => true },
    { divider: true },
    {
      linkText: 'Move',
      octicon: OpArrowInIconComponent,
      children: [
        { linkText: 'Move to top', octicon: MoveToTopIconComponent, disabled: true, onClick: () => { clicked.push('top'); return true; } },
        { linkText: 'Move down', octicon: ChevronDownIconComponent, onClick: () => { clicked.push('down'); return true; } },
        { linkText: 'Hidden child', hidden: true, onClick: () => true },
      ],
    },
    { linkText: 'Display hierarchy', checked: true, onClick: () => true },
    { linkText: 'Hidden root', hidden: true, onClick: () => true },
  ];

  const settle = settlePopover;
  const menu = () => within(fixture.nativeElement as HTMLElement).getByRole('menu', { name: 'Row actions', hidden: true });
  const subMenu = () => within(fixture.nativeElement as HTMLElement).getByRole('menu', { name: 'Move', hidden: true });
  const popover = () => fixture.componentInstance.menuElement.popoverElement!;
  const open = async () => { popover().showPopover(); await settle(); };

  beforeEach(async () => {
    await TestBed.configureTestingModule({ imports: [OpActionMenuComponent] }).compileComponents();
    clicked = [];
    fixture = TestBed.createComponent(OpActionMenuComponent);
    fixture.componentRef.setInput('items', items());
    fixture.componentRef.setInput('label', 'Row actions');
    await fixture.whenStable();
  });

  it('renders the items as a Primer ActionMenu', () => {
    const list = menu();

    const ownItems = within(list).getAllByRole('menuitem', { hidden: true }).filter((item) => item.closest('[role="menu"]') === list);

    expect(ownItems.map((item) => item.textContent?.trim())).toEqual(['Open', 'Copy', 'Link', 'Plain', 'Move']);
    expect(within(list).getByRole('menuitem', { name: 'Copy', hidden: true })).toHaveAttribute('aria-disabled', 'true');
    expect(within(list).getByRole('menuitem', { name: 'Link', hidden: true })).toHaveAttribute('href', '/x');
    expect(within(list).getByRole('separator', { hidden: true })).toBeInTheDocument();
    expect(within(list).getByRole('menuitem', { name: 'Move', hidden: true })).toHaveAttribute('aria-haspopup', 'menu');
    expect(within(subMenu()).getAllByRole('menuitem', { hidden: true })).toHaveLength(2);
  });

  it('puts labelClass on the label text and not on the label or the list item', () => {
    fixture.componentRef.setInput('items', [{ linkText: 'Bug', href: '/bug', labelClass: '__hl_uppercase __hl_foreground __hl_type_7' }]);
    fixture.detectChanges();

    const item = within(menu()).getByRole('menuitem', { name: 'Bug', hidden: true });
    const label = item.querySelector<HTMLElement>('.ActionListItem-label')!;

    expect(within(label).getByText('Bug')).toHaveClass('__hl_uppercase', '__hl_foreground', '__hl_type_7');
    expect(label).not.toHaveClass('__hl_uppercase');
    expect(item.closest('li')).not.toHaveClass('__hl_uppercase');
    expect(item).not.toHaveClass('__hl_uppercase');
  });

  it('renders the leading Octicon and a chevron on a submenu item', () => {
    const item = within(menu()).getByRole('menuitem', { name: 'Move', hidden: true });

    expect(item.querySelector('.ActionListItem-visual--leading svg[op-arrow-in-icon] path')?.getAttribute('d')).toBeTruthy();
    expect(item.querySelector('.ActionListItem-visual--trailing svg[chevron-right-icon] path')?.getAttribute('d')).toBeTruthy();
  });

  it('puts octiconClass on the leading Octicon', () => {
    fixture.componentRef.setInput('items', [{ linkText: 'Locked', octicon: LockIconComponent, octiconClass: '__hl_foreground __hl_status_3' }]);
    fixture.detectChanges();

    const item = within(menu()).getByRole('menuitem', { name: 'Locked', hidden: true });

    const lock = item.querySelector('svg[lock-icon]');

    expect(lock).toHaveClass('octicon-lock', '__hl_foreground', '__hl_status_3');
    expect(lock?.querySelector('path')?.getAttribute('d')).toBeTruthy();
  });

  it('puts dotClass on a dot in the leading visual and aligns its label with Octicon items', async () => {
    fixture.componentRef.setInput('items', [
      { linkText: 'New', dotClass: '__hl_dot __hl_status_1' },
      { linkText: 'Locked', octicon: LockIconComponent },
    ]);
    await open();

    const item = (name:string) => within(menu()).getByRole('menuitem', { name });
    const labelLeft = (name:string) => item(name).querySelector('.ActionListItem-label')!.getBoundingClientRect().left;

    expect(item('New').querySelector('.ActionListItem-visual--leading > .__hl_dot')).toHaveClass('__hl_status_1');
    expect(item('New').querySelector('.ActionListItem-label .__hl_dot')).toBeNull();
    expect(labelLeft('New')).toBe(labelLeft('Locked'));
  });

  it('centers a leading dot where Octicon items center their icon', async () => {
    fixture.componentRef.setInput('items', [
      { linkText: 'New', dotClass: '__hl_dot __hl_status_1' },
      { linkText: 'Locked', octicon: LockIconComponent },
    ]);
    await open();

    const visual = (name:string) => within(menu()).getByRole('menuitem', { name }).querySelector('.ActionListItem-visual--leading')!;
    const dot = visual('New').firstElementChild!;
    const dotStyle = getComputedStyle(dot, '::before');
    const dotCenter = dot.getBoundingClientRect().left + parseFloat(dotStyle.width) / 2;
    const lock = visual('Locked').querySelector('svg')!.getBoundingClientRect();

    expect(dotCenter).toBeCloseTo(lock.left + lock.width / 2, 0);
  });

  it('aligns labels beside legacy icons and Octicons', async () => {
    await open();

    const labelLeft = (name:string) => within(menu()).getByRole('menuitem', { name })
      .querySelector('.ActionListItem-label')!.getBoundingClientRect().left;

    expect(labelLeft('Open')).toBe(labelLeft('Move'));
  });

  it('runs onClick and reports the activation', async () => {
    await open();
    const activated:string[] = [];
    fixture.componentInstance.activated.subscribe((item) => activated.push(item.linkText ?? ''));

    fireEvent.click(within(menu()).getByRole('menuitem', { name: 'Open' }));

    expect(clicked).toEqual(['open']);
    expect(activated).toEqual(['Open']);
  });

  it('ignores disabled items', async () => {
    await open();

    fireEvent.click(within(menu()).getByRole('menuitem', { name: 'Copy' }));

    expect(clicked).toEqual([]);
  });

  it('leaves hidden items out at every depth', async () => {
    await open();
    expect(within(menu()).queryByRole('menuitem', { name: 'Hidden root' })).toBeNull();

    within(menu()).getByRole('menuitem', { name: 'Move' }).focus();
    await userEvent.keyboard('{ArrowRight}');
    await settle();

    expect(within(subMenu()).queryByRole('menuitem', { name: 'Hidden child' })).toBeNull();
    expect(within(subMenu()).getByRole('menuitem', { name: 'Move down' })).toBeInTheDocument();
  });

  it('renders a checked item as a menuitemcheckbox', async () => {
    await open();

    expect(within(menu()).getByRole('menuitemcheckbox', { name: 'Display hierarchy' })).toHaveAttribute('aria-checked', 'true');
  });

  it.each(['button', 'link'])('marks checked %s items with Primer\'s check mark and hides it on unchecked ones', async (kind) => {
    fixture.componentRef.setInput('items', [true, false].map((checked) => ({
      linkText: checked ? 'Checked' : 'Unchecked',
      checked,
      href: kind === 'link' ? '/x' : undefined,
      onClick: () => true,
    })));
    await fixture.whenStable();
    await open();

    const checked = within(menu()).getByRole('menuitemcheckbox', { name: 'Checked' });
    const unchecked = within(menu()).getByRole('menuitemcheckbox', { name: 'Unchecked' });
    const checkmark = (item:HTMLElement) => item.querySelector<SVGElement>('svg[check-icon].ActionListItem-singleSelectCheckmark')!;

    expect(checkmark(checked)).toHaveClass('octicon-check');
    expect(checkmark(checked)).toBeVisible();
    expect(checkmark(unchecked)).not.toBeVisible();
    expect(checked.querySelector('.FormControl-checkbox')).toBeNull();
    expect(checked).toHaveAttribute('aria-checked', 'true');
    expect(unchecked).toHaveAttribute('aria-checked', 'false');
  });

  it('leaves out a submenu whose items are all hidden, with its divider', async () => {
    fixture.componentRef.setInput('items', [
      { linkText: 'First', onClick: () => true },
      { divider: true },
      {
        linkText: 'Move',
        children: [{ linkText: 'Hidden', hidden: true, onClick: () => true }],
      },
    ]);
    await fixture.whenStable();

    expect(within(menu()).queryByRole('menuitem', { name: 'Move', hidden: true })).toBeNull();
    expect([...menu().children].map((child) => child.getAttribute('role'))).toEqual(['none']);
  });

  it('collapses dividers at the edges and around hidden items', async () => {
    fixture.componentRef.setInput('items', [
      { divider: true },
      { linkText: 'First', onClick: () => true },
      { divider: true },
      { linkText: 'Hidden', hidden: true, onClick: () => true },
      { divider: true },
      { linkText: 'Second', onClick: () => true },
      { divider: true },
    ]);
    await fixture.whenStable();

    const list = menu();
    const children = [...list.children].map((child) => child.getAttribute('role'));

    expect(children).toEqual(['none', 'separator', 'none']);
  });

  it('drops a trailing divider left behind by a hidden item', async () => {
    fixture.componentRef.setInput('items', [
      { linkText: 'First', onClick: () => true },
      { divider: true },
      { linkText: 'Hidden', hidden: true, onClick: () => true },
      { divider: true },
    ]);
    await fixture.whenStable();

    expect([...menu().children].map((child) => child.getAttribute('role'))).toEqual(['none']);
  });

  it('drops a trailing divider left behind by a hidden item in a submenu', async () => {
    fixture.componentRef.setInput('items', [
      {
        linkText: 'Move',
        children: [
          { linkText: 'First', onClick: () => true },
          { divider: true },
          { linkText: 'Hidden', hidden: true, onClick: () => true },
          { divider: true },
        ],
      },
    ]);
    await fixture.whenStable();

    expect([...subMenu().children].map((child) => child.getAttribute('role'))).toEqual(['none']);
  });

  it('keeps focus on an item whose label repeats when the items refresh', async () => {
    const second = { linkText: 'Open', href: '/b', onClick: () => true };
    fixture.componentRef.setInput('items', [{ linkText: 'Open', href: '/a', onClick: () => true }, second]);
    await fixture.whenStable();
    await open();
    within(menu()).getAllByRole('menuitem', { name: 'Open' })[1].focus();

    fixture.componentRef.setInput('items', [{ ...second }]);
    await fixture.whenStable();

    expect(document.activeElement).toHaveAttribute('href', '/b');
  });

  it('keeps the overlay anchored to the invoker without an anchor input', async () => {
    await open();
    fixture.detectChanges();
    await fixture.whenStable();

    expect(fixture.componentInstance.menuElement.overlay).toHaveAttribute('anchor', fixture.componentInstance.invokerId);
  });

  it('anchors the overlay to a given element instead of the invoker', async () => {
    const anchor = document.createElement('div');
    document.body.append(anchor);
    try {
      fixture.componentRef.setInput('anchor', anchor);
      await fixture.whenStable();

      expect((popover() as unknown as { anchorElement:Element|null }).anchorElement).toBe(anchor);
    } finally {
      anchor.remove();
    }
  });

  it('puts the item class on the list item, not the content', async () => {
    await open();
    const link = within(menu()).getByRole('menuitem', { name: 'Link' });

    expect(link).not.toHaveClass('detailsViewMenuItem');
    expect(link.closest('li')).toHaveClass('ActionListItem', 'detailsViewMenuItem');
  });

  it('omits the leading visual slot when an item has no icon', async () => {
    await open();
    const plain = within(menu()).getByRole('menuitem', { name: 'Plain' });

    expect(plain).not.toHaveClass('ActionListContent--visual16');
    expect(plain.querySelector('.ActionListItem-visual--leading')).toBeNull();
  });

  it('end-aligns the overlay when asked', async () => {
    fixture.componentRef.setInput('align', 'end');
    await fixture.whenStable();

    expect(fixture.componentInstance.menuElement.overlay).toHaveAttribute('align', 'end');
  });

  it('opens the submenu with ArrowRight and steps back with ArrowLeft', async () => {
    await open();
    within(menu()).getByRole('menuitem', { name: 'Move' }).focus();

    await userEvent.keyboard('{ArrowRight}');
    await settle();

    expect(within(subMenu()).getByRole('menuitem', { name: 'Move to top' })).toHaveFocus();

    await userEvent.keyboard('{ArrowLeft}');
    await settle();

    expect(popover()).toHaveAttribute('popover');
    expect(popover().matches(':popover-open')).toBe(true);
    expect(within(menu()).getByRole('menuitem', { name: 'Move' })).toHaveFocus();
  });

  it('closes only the submenu on Escape', async () => {
    await open();
    within(menu()).getByRole('menuitem', { name: 'Move' }).focus();
    await userEvent.keyboard('{ArrowRight}');
    await settle();

    await userEvent.keyboard('{Escape}');
    await settle();

    expect(popover().matches(':popover-open')).toBe(true);
    expect(within(menu()).getByRole('menuitem', { name: 'Move' })).toHaveFocus();
  });

  it.each(['ArrowRight', 'Enter', ' '])('keeps the submenu of a disabled item closed on %j', async (key) => {
    fixture.componentRef.setInput('items', [{
      linkText: 'Move',
      disabled: true,
      children: [{ linkText: 'Move up', onClick: () => { clicked.push('up'); return true; } }],
    }]);
    await fixture.whenStable();
    await open();
    const trigger = within(menu()).getByRole('menuitem', { name: 'Move' });
    trigger.focus();

    fireEvent.keyDown(trigger, { key });
    await settle();

    expect(subMenu().closest('anchored-position')!.matches(':popover-open')).toBe(false);
  });

  it('activates a submenu item and closes the whole menu', async () => {
    await open();
    within(menu()).getByRole('menuitem', { name: 'Move' }).focus();
    await userEvent.keyboard('{ArrowRight}');
    await settle();

    fireEvent.click(within(subMenu()).getByRole('menuitem', { name: 'Move down' }));
    await settle();

    expect(clicked).toEqual(['down']);
    expect(popover().matches(':popover-open')).toBe(false);
  });

  it('opens a submenu nested at the same position as its parent submenu', async () => {
    fixture.componentRef.setInput('items', [{
      linkText: 'Move',
      children: [{ linkText: 'More', children: [{ linkText: 'Deep', onClick: () => true }] }],
    }]);
    await fixture.whenStable();
    await open();
    within(menu()).getByRole('menuitem', { name: 'Move' }).focus();
    await userEvent.keyboard('{ArrowRight}');
    await settle();

    await userEvent.keyboard('{ArrowRight}');
    await settle();

    const nested = within(fixture.nativeElement as HTMLElement).getByRole('menu', { name: 'More', hidden: true });
    expect(within(nested).getByRole('menuitem', { name: 'Deep' })).toHaveFocus();
    expect(within(subMenu()).getByRole('menuitem', { name: 'More' })).toBeVisible();
  });
});

@Component({
  imports: [OpActionMenuComponent, OpActionMenuTriggerDirective],
  template: `
    <input aria-label="Elsewhere field">
    <op-action-menu [items]="items" label="Subject menu" align="end" (opening)="opened = opened + 1" (closed)="reasons.push($event)">
      <button opActionMenuTrigger>Subject</button>
    </op-action-menu>
    <op-action-menu [items]="items" label="Status menu" (closed)="reasons.push($event)">
      <button opActionMenuTrigger>Status</button>
    </op-action-menu>
    <button type="button">Elsewhere</button>
    <input aria-label="Dialog field">
  `,
  changeDetection: ChangeDetectionStrategy.OnPush,
})
class TriggerHostComponent {
  opened = 0;

  reasons:OpContextMenuCloseReason[] = [];

  items:OpContextMenuItem[] = [
    { linkText: 'Open', onClick: () => true },
    {
      linkText: 'Open dialog',
      onClick: () => {
        screen.getByRole('textbox', { name: 'Dialog field' }).focus();
        return true;
      },
    },
    { linkText: 'Move', children: [{ linkText: 'Move up', onClick: () => true }] },
  ];
}

describe('OpActionMenuComponent with a projected trigger', () => {
  let fixture:ComponentFixture<TriggerHostComponent>;
  let host:TriggerHostComponent;

  const settle = settlePopover;
  const trigger = () => screen.getByRole('button', { name: 'Subject' });
  const menu = () => screen.getByRole('menu', { name: 'Subject menu', hidden: true });
  const secondMenu = () => screen.getByRole('menu', { name: 'Status menu', hidden: true });
  const menuElement = () => (fixture.nativeElement as HTMLElement).querySelector<ActionMenuElement>('action-menu')!;
  const subMenu = () => within(menu()).getByRole('menu', { name: 'Move', hidden: true });
  // Primer focuses the first item a frame after the toggle task, which Firefox
  // may run after a settle; a key sent before then lands on the wrong item.
  const openWithClick = async () => {
    fireEvent.click(trigger());
    await waitFor(() => expect(menu()).toContainElement(document.activeElement as HTMLElement));
  };
  const openSubMenu = async () => {
    within(menu()).getByRole('menuitem', { name: 'Move' }).focus();
    await userEvent.keyboard('{ArrowRight}');
    await waitFor(() => expect(within(subMenu()).getByRole('menuitem', { name: 'Move up', hidden: true })).toHaveFocus());
  };

  beforeEach(async () => {
    await TestBed.configureTestingModule({ imports: [TriggerHostComponent] }).compileComponents();
    fixture = TestBed.createComponent(TriggerHostComponent);
    host = fixture.componentInstance;
    await fixture.whenStable();
  });

  it('wires the projected button as the menu invoker', () => {
    const button = trigger();

    expect(button).toHaveAttribute('aria-haspopup', 'menu');
    expect(button).toHaveAttribute('aria-expanded', 'false');
    expect(button).toHaveAttribute('aria-controls', menu().id);
    expect(button).toHaveAttribute('popovertarget', menuElement().overlay.id);
    expect(menuElement().overlay).toHaveAttribute('anchor', button.id);
    expect(menuElement().invokerElement).toBe(button);
    expect(screen.queryByRole('button', { name: 'Subject menu' })).toBeNull();
  });

  it('reports opening before the list is read and tracks aria-expanded', async () => {
    await openWithClick();

    expect(host.opened).toBe(1);
    expect(trigger()).toHaveAttribute('aria-expanded', 'true');
    expect(within(menu()).getAllByRole('menuitem')[0]).toHaveFocus();
  });

  it('closes with reason escape and leaves focus on the trigger', async () => {
    await openWithClick();

    fireEvent.keyDown(document.activeElement!, { key: 'Escape' });
    await settle();

    expect(host.reasons).toEqual(['escape']);
    expect(trigger()).toHaveAttribute('aria-expanded', 'false');
    expect(trigger()).toHaveFocus();
  });

  it('closes with reason action when an item activates', async () => {
    await openWithClick();

    fireEvent.click(within(menu()).getByRole('menuitem', { name: 'Open' }));
    await settle();

    expect(host.reasons).toEqual(['action']);
  });

  it('leaves focus in a dialog an action opened', async () => {
    await openWithClick();

    fireEvent.click(within(menu()).getByRole('menuitem', { name: 'Open dialog' }));
    await settle();

    expect(host.reasons).toEqual(['action']);
    expect(screen.getByRole('textbox', { name: 'Dialog field' })).toHaveFocus();
  });

  it('keeps focus on an outside control clicked while open (real pointer)', async () => {
    await openWithClick();

    await userEvent.click(screen.getByRole('textbox', { name: 'Elsewhere field' }));
    await settle();

    expect(host.reasons).toEqual(['outside']);
    expect(screen.getByRole('textbox', { name: 'Elsewhere field' })).toHaveFocus();
  });

  it('keeps focus where Tab moved it (real keyboard)', async () => {
    await openWithClick();

    await userEvent.tab();
    await settle();

    expect(host.reasons).toEqual(['outside']);
    expect(trigger()).not.toHaveFocus();
  });

  it('reports a submenu Escape followed by an outside close as outside (real pointer)', async () => {
    await openWithClick();
    await openSubMenu();

    await userEvent.keyboard('{Escape}');
    await waitFor(() => expect(subMenu().closest('anchored-position')!.matches(':popover-open')).toBe(false));
    expect(host.reasons).toEqual([]);

    await userEvent.click(screen.getByRole('button', { name: 'Elsewhere' }));
    await settle();

    expect(host.reasons).toEqual(['outside']);
  });

  it('hands focus to a second menu opened while the first is open (real pointer)', async () => {
    await openWithClick();

    await userEvent.click(screen.getByRole('button', { name: 'Status' }));
    await settle();

    expect(host.reasons).toEqual(['outside']);
    expect(within(secondMenu()).getAllByRole('menuitem')[0]).toHaveFocus();
  });
});

@Component({
  imports: [OpActionMenuComponent, OpActionMenuTriggerDirective],
  template: `
    <op-action-menu [items]="items()" label="Create menu" (opening)="cancelOpening() && $event.preventDefault()">
      <button opActionMenuTrigger [attr.aria-disabled]="ariaDisabled() || null" [disabled]="disabled()">Create</button>
    </op-action-menu>
    <input type="text" aria-label="Next" />
  `,
})
class OpeningHostComponent {
  readonly items = signal<OpContextMenuItem[]>([]);

  readonly cancelOpening = signal(false);

  readonly ariaDisabled = signal(false);

  readonly disabled = signal(false);
}

describe('OpActionMenuComponent opening', () => {
  let fixture:ComponentFixture<OpeningHostComponent>;
  let host:OpeningHostComponent;

  const settle = settlePopover;
  const threeItems = ():OpContextMenuItem[] => [
    { linkText: 'Bug', onClick: () => true },
    { linkText: 'Task', onClick: () => true },
    { linkText: 'Epic', onClick: () => true },
  ];
  const trigger = () => screen.getByRole('button', { name: 'Create' });
  const next = () => screen.getByRole('textbox', { name: 'Next' });
  const menu = () => screen.getByRole('menu', { name: 'Create menu', hidden: true });
  const overlay = () => (fixture.nativeElement as HTMLElement).querySelector<ActionMenuElement>('action-menu')!.overlay;
  const isOpen = () => overlay().matches(':popover-open');
  const arrive = async (items:OpContextMenuItem[]) => {
    host.items.set(items);
    await fixture.whenStable();
    await settle();
  };
  const openWithItems = async () => {
    await arrive(threeItems());
    await userEvent.click(trigger());
    await waitFor(() => expect(menu()).toContainElement(document.activeElement as HTMLElement));
  };

  beforeEach(async () => {
    await TestBed.configureTestingModule({ imports: [OpeningHostComponent] }).compileComponents();
    fixture = TestBed.createComponent(OpeningHostComponent);
    host = fixture.componentInstance;
    await fixture.whenStable();
  });

  afterEach(() => fixture.destroy());

  it('stays closed when an opening listener prevents the opening', async () => {
    host.cancelOpening.set(true);
    await arrive(threeItems());

    await userEvent.click(trigger());
    await settle();

    expect(isOpen()).toBe(false);
    expect(trigger()).toHaveAttribute('aria-expanded', 'false');
  });

  it('opens programmatically as a normal opening', async () => {
    host.items.set(threeItems());
    trigger().focus();

    expect(fixture.debugElement.query(By.directive(OpActionMenuComponent)).componentInstance.open()).toBe(true);
    await waitFor(() => expect(screen.getByRole('menuitem', { name: 'Bug' })).toHaveFocus());

    expect(trigger()).toHaveAttribute('aria-expanded', 'true');
    await userEvent.keyboard('{ArrowDown}');
    expect(screen.getByRole('menuitem', { name: 'Task' })).toHaveFocus();
    await userEvent.keyboard('{Escape}');
    await settle();
    expect(trigger()).toHaveFocus();
  });

  it('returns focus to the trigger on Escape and after an item', async () => {
    await openWithItems();

    await userEvent.keyboard('{Escape}');
    await settle();

    expect(isOpen()).toBe(false);
    expect(trigger()).toHaveFocus();

    await userEvent.click(trigger());
    await waitFor(() => expect(menu()).toContainElement(document.activeElement as HTMLElement));
    await userEvent.keyboard('{Enter}');
    await settle();

    expect(isOpen()).toBe(false);
    expect(trigger()).toHaveFocus();
  });

  it('closes on Tab and moves focus to the next control', async () => {
    await openWithItems();

    await userEvent.tab();
    await settle();

    expect(isOpen()).toBe(false);
    expect(trigger()).toHaveAttribute('aria-expanded', 'false');
    expect(next()).toHaveFocus();
  });

  it('opens nothing for an aria-disabled trigger', async () => {
    host.ariaDisabled.set(true);
    await arrive(threeItems());

    await userEvent.click(trigger(), { force: true });
    await settle();

    expect(trigger()).toHaveAttribute('popovertarget', overlay().id);
    expect(isOpen()).toBe(false);
    expect(trigger()).toHaveAttribute('aria-expanded', 'false');
  });

  it('opens nothing for a natively disabled trigger', async () => {
    host.disabled.set(true);
    await arrive(threeItems());

    overlay().showPopover();
    await settle();

    expect(trigger()).toHaveAttribute('popovertarget', overlay().id);
    expect(isOpen()).toBe(false);
    expect(trigger()).toHaveAttribute('aria-expanded', 'false');
  });

  it('closes when its trigger becomes disabled', async () => {
    await openWithItems();

    host.ariaDisabled.set(true);
    await fixture.whenStable();
    await settle();

    expect(isOpen()).toBe(false);
    expect(trigger()).toHaveAttribute('aria-expanded', 'false');
  });
});

@Component({
  imports: [OpActionMenuComponent, OpActionMenuTriggerDirective, OpTooltipDirective],
  template: `
    <op-action-menu [items]="items" label="Reminder menu" (opening)="cancelOpening() && $event.preventDefault()">
      <button opActionMenuTrigger opTooltip label="Set reminder">R</button>
    </op-action-menu>
  `,
})
class TooltipHostComponent {
  items:OpContextMenuItem[] = [{ linkText: 'Tomorrow', onClick: () => true }];

  readonly cancelOpening = signal(false);
}

describe('OpActionMenuComponent with a tooltip on its trigger', () => {
  let fixture:ComponentFixture<TooltipHostComponent>;

  const trigger = () => screen.getByRole('button', { name: 'Set reminder' });
  const tooltip = () => (fixture.nativeElement as HTMLElement).querySelector('tool-tip')!;

  beforeEach(async () => {
    const corner = document.createElement('div');
    corner.dataset.testid = 'pointer-rest';
    corner.style.cssText = 'position:fixed; right:0; bottom:0; width:10px; height:10px';
    document.body.append(corner);
    await userEvent.hover(page.getByTestId('pointer-rest'));
    corner.remove();

    await TestBed.configureTestingModule({ imports: [TooltipHostComponent] }).compileComponents();
    fixture = TestBed.createComponent(TooltipHostComponent);
    await fixture.whenStable();
  });

  afterEach(() => fixture.destroy());

  it('keeps the tooltip closed when the pointer enters the trigger while the menu is open', async () => {
    trigger().focus();
    await userEvent.keyboard('{Enter}');
    await waitFor(() => expect(screen.getByRole('menuitem', { name: 'Tomorrow' })).toHaveFocus());

    await userEvent.hover(trigger());
    await settlePopover();

    expect(tooltip().matches(':popover-open')).toBe(false);
  });

  it('still shows the tooltip on hover after an opening was canceled', async () => {
    fixture.componentInstance.cancelOpening.set(true);
    trigger().focus();
    await userEvent.keyboard('{Enter}');
    await settlePopover();
    trigger().blur();
    await settlePopover();

    await userEvent.hover(trigger());

    await waitFor(() => expect(tooltip().matches(':popover-open')).toBe(true));
  });
});

@Component({
  imports: [OpActionMenuComponent, OpActionMenuTriggerDirective],
  template: `
    <div style="display: flex; justify-content: flex-end; width: 400px">
      <op-action-menu [items]="items" label="Column menu" align="end">
        <button opActionMenuTrigger>Status</button>
      </op-action-menu>
    </div>
  `,
})
class EndAlignedHostComponent {
  readonly items:OpContextMenuItem[] = [
    { linkText: 'Sort', onClick: () => true },
    { linkText: 'Insert a column to the left of this one', onClick: () => true },
  ];
}

describe('OpActionMenuComponent positioning', () => {
  let fixture:ComponentFixture<EndAlignedHostComponent>;

  const trigger = () => screen.getByRole('button', { name: 'Status' });
  const menu = () => screen.getByRole('menu', { name: 'Column menu', hidden: true });
  const overlay = () => menu().closest<HTMLElement>('anchored-position')!;

  beforeEach(async () => {
    await TestBed.configureTestingModule({ imports: [EndAlignedHostComponent] }).compileComponents();
    fixture = TestBed.createComponent(EndAlignedHostComponent);
    await fixture.whenStable();
  });

  it('opens flush with its trigger when last placed close to the viewport edge', async () => {
    overlay().style.left = '300px';

    fireEvent.click(trigger());
    await waitFor(() => expect(menu()).toContainElement(document.activeElement as HTMLElement));
    await settlePopover();

    expect(Math.round(overlay().getBoundingClientRect().right)).toBe(Math.round(trigger().getBoundingClientRect().right));
  });
});
