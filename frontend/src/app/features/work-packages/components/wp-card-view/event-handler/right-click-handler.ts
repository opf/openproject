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

import { Injector } from '@angular/core';
import { CardEventHandler } from 'core-app/features/work-packages/components/wp-card-view/event-handler/card-view-handler-registry';
import { WorkPackageCardViewComponent } from 'core-app/features/work-packages/components/wp-card-view/wp-card-view.component';
import { WorkPackageViewSelectionGesturesService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-selection-gestures.service';
import { uiStateLinkClass } from 'core-app/features/work-packages/components/wp-fast-table/builders/ui-state-link-builder';
import { debugLog } from 'core-app/shared/helpers/debug_output';
import { WorkPackageCardViewService } from 'core-app/features/work-packages/components/wp-card-view/services/wp-card-view.service';
import { OpActionMenuService } from 'core-app/shared/components/op-context-menu/action-menu/op-action-menu.service';
import { PositionArgs, WorkPackageViewContextMenu } from 'core-app/shared/components/op-context-menu/wp-context-menu/wp-view-context-menu.directive';
import { WorkPackageCardDragAndDropService } from 'core-app/features/work-packages/components/wp-card-view/services/wp-card-drag-and-drop.service';
import { MoveToBottomIconComponent, MoveToTopIconComponent, OpArrowInIconComponent } from '@openproject/octicons-angular';
import { OpContextMenuItem } from 'core-app/shared/components/op-context-menu/op-context-menu.types';
import { LazyInject } from 'core-app/shared/helpers/angular/lazy-inject.decorator';
import { isInsideDisabledControl, isInsideMenuControl } from 'core-common/interactive-element-helper';
import { EventType } from 'core-app/features/work-packages/routing/wp-view-base/event-handling/event-handler-registry';

export class CardRightClickHandler implements CardEventHandler {
  // Injections
  @LazyInject() selectionGestures:WorkPackageViewSelectionGesturesService;

  @LazyInject() wpCardView:WorkPackageCardViewService;

  @LazyInject() opActionMenu:OpActionMenuService;

  constructor(public readonly injector:Injector,
    _card:WorkPackageCardViewComponent) {
  }

  public get EVENT():EventType {
    return 'contextmenu'; // N.B.: contextmenu is not supported by Safari on iOS.
  }

  public get SELECTOR() {
    return '[data-test-selector="op-wp-single-card"]';
  }

  public eventScope(card:WorkPackageCardViewComponent) {
    return card.container.nativeElement;
  }

  public handleEvent(card:WorkPackageCardViewComponent, evt:Event) {
    const target = evt.target as HTMLElement;

    // We want to keep the original context menu on hrefs
    // (currently, this is only the id)
    if (target.closest(`.${uiStateLinkClass}`)) {
      debugLog('Allowing original context menu on state link');
      return true;
    }

    if (isInsideDisabledControl(target) || isInsideMenuControl(target)) {
      return true;
    }

    evt.preventDefault();
    evt.stopPropagation();

    // Locate the card from event
    const element = target.closest<HTMLElement>('wp-single-card')!;
    const wpId = element.dataset.workPackageId;

    if (!wpId) {
      return true;
    }
    this.selectionGestures.handleContextMenu(wpId, this.wpCardView.renderedCards, element.dataset.classIdentifier);

    const handler = new WorkPackageCardContextMenu(this.injector, wpId, evt.target as HTMLElement, {}, card.showInfoButton, card.cardDragDrop);
    this.opActionMenu.show(handler, evt);

    return false;
  }
}

class WorkPackageCardContextMenu extends WorkPackageViewContextMenu {
  constructor(injector:Injector,
    workPackageId:string,
    element:HTMLElement,
    additionalPositionArgs:PositionArgs,
    allowSplitScreenActions:boolean,
    private readonly cardDragDrop:WorkPackageCardDragAndDropService) {
    super(injector, workPackageId, element, additionalPositionArgs, allowSplitScreenActions);
    // The base constructor builds the items before `cardDragDrop` is assigned.
    this.addMoveItems();
  }

  private addMoveItems():void {
    if (this.selectedWorkPackages.length !== 1 || !this.cardDragDrop.canMoveToEdge(this.workPackage)) {
      return;
    }

    const order = this.cardDragDrop.currentOrder;
    const index = order.indexOf(this.workPackageId);
    const entries:(Required<Pick<OpContextMenuItem, 'linkText'|'octicon'|'disabled'>> & { edge:'top'|'bottom' })[] = [
      { edge: 'top', linkText: I18n.t('js.label_sort_highest'), octicon: MoveToTopIconComponent, disabled: index === 0 },
      { edge: 'bottom', linkText: I18n.t('js.label_sort_lowest'), octicon: MoveToBottomIconComponent, disabled: index === order.length - 1 },
    ];

    this.itemGroups.prepend('move', {
      linkText: I18n.t('js.button_move_to_position'),
      octicon: OpArrowInIconComponent,
      children: entries.map(({ edge, linkText, octicon, disabled }) => ({
        linkText,
        octicon,
        disabled,
        onClick: () => {
          void this.cardDragDrop.moveToEdge(this.workPackageId, edge);
          return true;
        },
      })),
    });
    this.items = this.itemGroups.items;
  }
}
