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

import { fireEvent } from '@testing-library/dom';
import type { Mock, MockInstance } from 'vitest';
import AiTextTransformPaneController from './ai-text-transform-pane.controller';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import { nextTask } from 'core-common/testing/timing';

describe('AiTextTransformPaneController', () => {
  let ctx:StimulusTestContext;

  const CLOSE_FORM_ID = 'ai-text-transform-pane-close';
  const action = (event:string, name:string) => `data-action="${event}->ai-text-transform-pane#${name}"`;

  const HTML = `
<div data-controller="ai-text-transform-pane"
     data-ai-text-transform-pane-close-form-value="${CLOSE_FORM_ID}"
     data-action="keydown.esc->ai-text-transform-pane#close resize@window->ai-text-transform-pane#keepInViewport turbo:submit-end->ai-text-transform-pane#submitEnded turbo:submit-start->ai-text-transform-pane#submitStarted">
  <div data-ai-text-transform-pane-target="pane" role="dialog" aria-label="AI result" tabindex="-1"
       style="position: fixed; top: 40px; right: 16px; width: 340px; height: 260px; max-width: calc(100vw - 32px);">
    <div data-testid="header" ${action('pointerdown', 'beginDrag')}>
      <span><svg data-testid="grip-icon" width="16" height="16"></svg></span>
      <a href="#">Link</a>
      <button type="button" aria-label="Close" ${action('click', 'close')}>×</button>
    </div>
    <span data-testid="resize-bottom-left" data-edge="bottom-left" ${action('pointerdown', 'beginResize')}></span>
    <span data-testid="resize-bottom-right" data-edge="bottom-right" ${action('pointerdown', 'beginResize')}></span>
  </div>
</div>`;

  const wrapper = () => ctx.container.querySelector<HTMLElement>('[data-controller="ai-text-transform-pane"]');
  const pane = () => ctx.screen.getByRole('dialog', { name: 'AI result' });
  const closeButton = () => ctx.screen.getByRole('button', { name: 'Close' });
  const link = () => ctx.screen.getByRole('link', { name: 'Link' });
  const rect = () => pane().getBoundingClientRect().toJSON() as DOMRect;
  const byTestId = (id:string) => ctx.screen.getByTestId(id);

  function dragBy(handle:HTMLElement, dx:number, dy:number, button = 0):void {
    const start = handle.getBoundingClientRect();
    const end = { clientX: start.left + dx, clientY: start.top + dy };
    fireEvent.pointerDown(handle, { clientX: start.left, clientY: start.top, button });
    fireEvent.pointerMove(window, end);
    fireEvent.pointerUp(window, end);
  }

  function pressEscape():void {
    fireEvent.keyDown(pane(), { key: 'Escape' });
  }

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'ai-text-transform-pane': AiTextTransformPaneController } });
    await ctx.mount(HTML);
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.restoreAllMocks();
    // Unpinning before the controller disconnects keeps the remembered geometry from leaking into the next test.
    ctx.container.querySelector('[data-ai-text-transform-pane-target="pane"]')?.removeAttribute('style');
    ctx.dispose();
  });

  it('focuses the pane on connect', () => {
    expect(pane()).toHaveFocus();
  });

  describe('dragging', () => {
    it('moves the pane by the header and pins it with left and top', () => {
      const before = rect();
      dragBy(byTestId('header'), -20, 30);

      expect(pane()).toHaveStyle({ left: `${before.left - 20}px`, top: `${before.top + 30}px` });
      expect(pane().style.right).toBe('auto');
      expect(pane().style.bottom).toBe('auto');
    });

    it('moves the pane by the grip icon in the header', () => {
      const before = rect();
      dragBy(byTestId('grip-icon'), -10, 10);

      expect(rect().left).toBe(before.left - 10);
      expect(rect().top).toBe(before.top + 10);
    });

    it('does not start a drag on interactive elements in the header', () => {
      const before = rect();
      dragBy(closeButton(), -20, 30);
      dragBy(link(), -20, 30);

      expect(rect()).toEqual(before);
    });

    it('does not start a drag with a secondary button', () => {
      const before = rect();
      dragBy(byTestId('header'), -20, 30, 2);

      expect(rect()).toEqual(before);
    });

    it('keeps the pane inside the viewport', () => {
      dragBy(byTestId('header'), -5000, -5000);
      expect(pane()).toHaveStyle({ left: '8px', top: '8px' });

      dragBy(byTestId('header'), 5000, 5000);
      expect(rect().right).toBe(window.innerWidth - 8);
      expect(rect().bottom).toBe(window.innerHeight - 8);
    });

    it('keeps the whole of a pane shorter than the minimum height inside the viewport', () => {
      pane().style.height = '150px';
      dragBy(byTestId('header'), 0, 5000);

      expect(rect().height).toBe(150);
      expect(rect().bottom).toBe(window.innerHeight - 8);
    });

    it('keeps the pane below the top bar', () => {
      ctx.container.insertAdjacentHTML(
        'afterbegin',
        '<header class="op-app-header" style="position: fixed; top: 0; left: 0; width: 100%; height: 55px;"></header>',
      );
      dragBy(byTestId('header'), 0, -5000);

      expect(rect().top).toBe(63);
    });

    it('stops following the pointer after pointerup', () => {
      dragBy(byTestId('header'), -20, 30);
      const after = rect();
      fireEvent.pointerMove(window, { clientX: 0, clientY: 0 });

      expect(rect()).toEqual(after);
    });

    it('stops following the pointer after pointercancel', () => {
      const header = byTestId('header');
      const start = header.getBoundingClientRect();
      const before = rect();
      fireEvent.pointerDown(header, { clientX: start.left, clientY: start.top });
      fireEvent.pointerCancel(window, { clientX: start.left, clientY: start.top });
      fireEvent.pointerMove(window, { clientX: start.left - 20, clientY: start.top + 30 });

      expect(rect()).toEqual(before);
    });

    it('stops the previous pointer action when a new one starts', () => {
      const before = rect();
      const header = byTestId('header').getBoundingClientRect();
      const handle = byTestId('resize-bottom-right');
      const start = handle.getBoundingClientRect();
      fireEvent.pointerDown(byTestId('header'), { clientX: header.left, clientY: header.top });
      fireEvent.pointerDown(handle, { clientX: start.left, clientY: start.top });
      fireEvent.pointerMove(window, { clientX: start.left - 10, clientY: start.top - 10 });
      fireEvent.pointerUp(window);

      expect(rect().left).toBe(before.left);
      expect(rect().width).toBe(before.width - 10);
    });
  });

  describe('resizing', () => {
    it('clamps the bottom-right handle to the minimum size and the viewport', () => {
      const handle = byTestId('resize-bottom-right');
      dragBy(handle, -5000, -5000);
      expect(rect().width).toBe(320);
      expect(rect().height).toBe(240);

      dragBy(handle, 5000, 5000);
      expect(rect().right).toBe(window.innerWidth - 8);
      expect(rect().bottom).toBe(window.innerHeight - 8);
    });

    it('moves the left edge with the bottom-left handle', () => {
      const before = rect();
      dragBy(byTestId('resize-bottom-left'), -30, 0);

      expect(rect().left).toBe(before.left - 30);
      expect(rect().width).toBe(before.width + 30);
      expect(rect().right).toBe(before.right);
      expect(rect().height).toBe(before.height);
    });

    it('resizes width and height together with the bottom-left handle', () => {
      const before = rect();
      dragBy(byTestId('resize-bottom-left'), -30, 40);

      expect(rect().left).toBe(before.left - 30);
      expect(rect().right).toBe(before.right);
      expect(rect().top).toBe(before.top);
      expect(rect().height).toBe(before.height + 40);
    });

    it('keeps the height content-driven when a corner is dragged sideways with a little wobble', () => {
      pane().style.height = '';
      const before = rect();
      dragBy(byTestId('resize-bottom-left'), -45, 14);

      expect(rect().width).toBe(before.width + 45);
      expect(pane().style.height).toBe('');
    });

    it('keeps resizing the height for the rest of a drag once it went vertical', () => {
      const handle = byTestId('resize-bottom-right');
      const start = handle.getBoundingClientRect();
      const before = rect();
      fireEvent.pointerDown(handle, { clientX: start.left, clientY: start.top, button: 0 });
      fireEvent.pointerMove(window, { clientX: start.left, clientY: start.top + 40 });
      fireEvent.pointerMove(window, { clientX: start.left, clientY: start.top + 5 });
      fireEvent.pointerUp(window, { clientX: start.left, clientY: start.top + 5 });

      expect(rect().height).toBe(before.height + 5);
    });

    it('keeps the right edge when the bottom-left handle grows past the stylesheet max-width', () => {
      const before = rect();
      dragBy(byTestId('resize-bottom-left'), -5000, 0);

      expect(rect().left).toBe(8);
      expect(rect().right).toBe(before.right);
    });
  });

  describe('geometry', () => {
    it('is restored when the pane is replaced', async () => {
      dragBy(byTestId('header'), -20, 30);
      dragBy(byTestId('resize-bottom-right'), -10, 10);
      const geometry = rect();

      wrapper()!.remove();
      await ctx.mount(HTML);

      expect(rect()).toEqual(geometry);
    });

    it('is brought back into the viewport when restored', async () => {
      dragBy(byTestId('header'), -20, 30);
      pane().style.left = '5000px';

      wrapper()!.remove();
      await ctx.mount(HTML);

      expect(rect().right).toBe(window.innerWidth - 8);
    });

    it('is brought back into the viewport when the window resizes', () => {
      dragBy(byTestId('header'), -20, 30);
      pane().style.left = '5000px';

      fireEvent.resize(window);

      expect(rect().right).toBe(window.innerWidth - 8);
    });

    it('keeps a resized pane inside the viewport when the window shrinks', () => {
      dragBy(byTestId('resize-bottom-right'), 10, 20);
      pane().style.width = `${window.innerWidth * 2}px`;
      pane().style.height = `${window.innerHeight * 2}px`;

      fireEvent.resize(window);

      expect(rect().left).toBe(8);
      expect(rect().right).toBe(window.innerWidth - 8);
      expect(rect().bottom).toBe(window.innerHeight - 8);
    });

    describe('when the result grows a pinned pane', () => {
      function growResult():HTMLElement {
        Object.assign(pane().style, { height: '', display: 'flex', flexDirection: 'column' });
        pane().insertAdjacentHTML(
          'beforeend',
          `<div style="flex: 1; overflow: auto;"><div style="height: ${window.innerHeight * 2}px;"></div></div>
           <button type="button">Replace</button>`,
        );
        return ctx.screen.getByRole('button', { name: 'Replace' });
      }

      function dragHalfwayDown():number {
        dragBy(byTestId('header'), 0, window.innerHeight / 2);
        return rect().top;
      }

      it('keeps the pane at its place and inside the window with its footer visible', () => {
        const top = dragHalfwayDown();
        const replace = growResult();

        expect(rect().top).toBe(top);
        expect(rect().bottom).toBe(window.innerHeight - 8);
        expect(replace.getBoundingClientRect().bottom).toBeLessThanOrEqual(window.innerHeight - 8);
      });

      it('lets the pane grow again when it is dragged up', () => {
        dragHalfwayDown();
        growResult();
        dragBy(byTestId('header'), 0, -window.innerHeight);

        expect(rect().top).toBe(8);
        expect(rect().bottom).toBe(window.innerHeight - 8);
      });

      it('can be dragged back down after it grew from being dragged up', () => {
        const top = dragHalfwayDown();
        growResult();
        dragBy(byTestId('header'), 0, -50);
        dragBy(byTestId('header'), 0, 50);

        expect(rect().top).toBe(top);
        expect(rect().bottom).toBe(window.innerHeight - 8);
      });

      it('keeps the next pane at the remembered place and inside the window', async () => {
        const top = dragHalfwayDown();
        wrapper()!.remove();
        await ctx.mount(HTML);
        const replace = growResult();

        expect(rect().top).toBe(top);
        expect(rect().bottom).toBe(window.innerHeight - 8);
        expect(replace.getBoundingClientRect().bottom).toBeLessThanOrEqual(window.innerHeight - 8);
      });

      it('moves the next pane up when too little room is left below the remembered place', async () => {
        dragHalfwayDown();
        pane().style.top = `${window.innerHeight - 100}px`;
        wrapper()!.remove();
        await ctx.mount(HTML);
        growResult();

        expect(rect().top).toBe(window.innerHeight - 240 - 8);
        expect(rect().bottom).toBe(window.innerHeight - 8);
      });
    });
  });

  describe('closing', () => {
    it('submits the close form on Escape when it exists', () => {
      ctx.appendHTML(`<form id="${CLOSE_FORM_ID}"></form>`);
      const form = document.getElementById(CLOSE_FORM_ID) as HTMLFormElement;
      const submit = vi.spyOn(form, 'requestSubmit').mockImplementation(() => undefined);

      pressEscape();

      expect(submit).toHaveBeenCalled();
      expect(pane()).toBeInTheDocument();
    });

    describe('when a form in the pane finishes its request', () => {
      function submitEnd(formId:string, detail:{ success?:boolean }):void {
        pane().insertAdjacentHTML('beforeend', `<form id="${formId}"></form>`);
        const form = document.getElementById(formId) as HTMLFormElement;
        form.dispatchEvent(new CustomEvent('turbo:submit-end', { bubbles: true, detail }));
      }

      it('keeps the pane when the close request succeeds', () => {
        submitEnd(CLOSE_FORM_ID, { success: true });

        expect(pane()).toBeInTheDocument();
      });

      it('keeps the pane when the close request was aborted by a newer one', () => {
        submitEnd(CLOSE_FORM_ID, {});

        expect(pane()).toBeInTheDocument();
      });

      it('removes the pane when the close request fails', () => {
        const removedPane = pane();
        submitEnd(CLOSE_FORM_ID, { success: false });

        expect(removedPane).not.toBeInTheDocument();
      });

      it('keeps the pane when another form fails', () => {
        submitEnd('ai-text-transform-pane-apply', { success: false });

        expect(pane()).toBeInTheDocument();
      });
    });

    it('does not let Escape reach surrounding dialogs', () => {
      const outerListener = vi.fn();
      ctx.container.addEventListener('keydown', outerListener);
      pressEscape();

      expect(outerListener).not.toHaveBeenCalled();
    });

    it('removes the pane on Escape without a close form', () => {
      const removedPane = pane();
      pressEscape();

      expect(removedPane).not.toBeInTheDocument();
    });

    it('removes the pane with the header close button', () => {
      const removedPane = pane();
      fireEvent.click(closeButton());

      expect(removedPane).not.toBeInTheDocument();
    });
  });
  describe('streaming output', () => {
    const scrollArea = () => byTestId('scroll-area');
    const lines = (count:number) => '<p style="margin: 0; height: 20px;">Line</p>'.repeat(count);
    const distanceToEnd = () => scrollArea().scrollHeight - scrollArea().scrollTop - scrollArea().clientHeight;

    const details = (open:boolean, lineCount:number) =>
      `<details${open ? ' open' : ''}><summary style="height: 20px;">More</summary>${lines(lineCount)}</details>`;

    const banner = (attributes:string) =>
      `<div style="height: 20px;" ${attributes}><span data-ai-text-transform-pane-target="errorMessage"></span></div>`;

    const runState = (state:string) => `<span hidden data-ai-text-transform-pane-target="state" data-state="${state}" data-seq="0"
      data-poll-url="/ai/text_transform_panes/run?request_id=request&scope=document"></span>`;

    async function mountScrollArea(output = '', banners = ''):Promise<void> {
      pane().insertAdjacentHTML('beforeend', `
        <div data-testid="scroll-area" data-ai-text-transform-pane-target="scroll" style="overflow: auto; height: 100px;">
          ${banners}<div data-testid="output">${output}</div>
        </div>`);
      await ctx.nextFrame();
    }

    function isInScrollView(element:HTMLElement):boolean {
      const area = scrollArea().getBoundingClientRect();
      const { top, bottom } = element.getBoundingClientRect();
      return top >= area.top && bottom <= area.bottom;
    }

    async function showLines(count:number):Promise<void> {
      byTestId('output').innerHTML = lines(count);
      await ctx.nextFrame();
    }

    async function scrollTo(top:number):Promise<void> {
      scrollArea().scrollTop = top;
      fireEvent.scroll(scrollArea());
      await ctx.nextFrame();
    }

    it('follows new output while scrolled to the end', async () => {
      await mountScrollArea();
      await showLines(20);
      expect(scrollArea().scrollTop).toBeGreaterThan(0);
      expect(distanceToEnd()).toBe(0);

      await showLines(30);
      expect(distanceToEnd()).toBe(0);
    });

    it('stops following once the user scrolls up', async () => {
      await mountScrollArea();
      await showLines(20);
      await scrollTo(50);
      await showLines(30);

      expect(scrollArea().scrollTop).toBe(50);
    });

    it('follows again once the user scrolls back to the end', async () => {
      await mountScrollArea();
      await showLines(20);
      await scrollTo(0);
      await scrollTo(scrollArea().scrollHeight);
      await showLines(30);

      expect(distanceToEnd()).toBe(0);
    });

    it('keeps following when the pane is resized at the end', async () => {
      await mountScrollArea();
      await showLines(20);
      scrollArea().style.height = '60px';
      await ctx.nextFrame();

      expect(distanceToEnd()).toBe(0);
    });

    it('keeps following when the pane shrinks before the scroll event of following', async () => {
      await mountScrollArea();
      await nextTask();
      byTestId('output').innerHTML = lines(20);
      await Promise.resolve();
      scrollArea().style.height = '60px';
      await ctx.nextFrame();
      await ctx.nextFrame();
      await showLines(30);

      expect(distanceToEnd()).toBe(0);
    });

    it('follows again when the pane shrinks right after the user scrolled back to the end', async () => {
      await mountScrollArea();
      await showLines(20);
      await scrollTo(0);
      scrollArea().scrollTop = scrollArea().scrollHeight;
      scrollArea().style.height = '60px';
      await ctx.nextFrame();
      await ctx.nextFrame();
      await showLines(30);

      expect(distanceToEnd()).toBe(0);
    });

    [2, 2.5].forEach((nudge) => {
      it(`keeps following after a ${nudge}px nudge up whose scroll event comes first`, async () => {
        await mountScrollArea();
        await showLines(20);
        await scrollTo(scrollArea().scrollTop - nudge);
        await showLines(30);

        expect(distanceToEnd()).toBe(0);
      });

      it(`keeps following after a ${nudge}px nudge up that new output overtakes`, async () => {
        await mountScrollArea();
        await showLines(20);
        scrollArea().scrollTop -= nudge;
        byTestId('output').innerHTML = lines(30);
        await ctx.nextFrame();
        await showLines(40);

        expect(distanceToEnd()).toBe(0);
      });
    });

    it('marks the scroll area while more output sits below the visible part', async () => {
      await mountScrollArea();
      await showLines(20);
      expect(scrollArea()).not.toHaveClass('op-ai-result-pane--more-below');

      await scrollTo(0);
      expect(scrollArea()).toHaveClass('op-ai-result-pane--more-below');

      await scrollTo(scrollArea().scrollHeight);
      expect(scrollArea()).not.toHaveClass('op-ai-result-pane--more-below');
    });

    it('opens a long finished result at its start and marks that more follows', async () => {
      await mountScrollArea(lines(20));

      expect(scrollArea().scrollTop).toBe(0);
      expect(scrollArea()).toHaveClass('op-ai-result-pane--more-below');
    });

    it('follows output that grows without new nodes while the run generates', async () => {
      vi.spyOn(window, 'fetch').mockReturnValue(new Promise(() => {}));
      await mountScrollArea(lines(20) + details(false, 10), runState('generating'));
      await scrollTo(scrollArea().scrollHeight);
      ctx.container.querySelector('details')!.open = true;
      await ctx.nextFrame();

      expect(distanceToEnd()).toBe(0);
    });

    it('keeps a finished result where it is when its content grows without new nodes', async () => {
      await mountScrollArea(lines(20) + details(false, 10), runState('done'));
      await scrollTo(scrollArea().scrollHeight);
      ctx.container.querySelector('details')!.open = true;
      await ctx.nextFrame();

      expect(isInScrollView(ctx.container.querySelector('summary')!)).toBe(true);
      expect(scrollArea()).toHaveClass('op-ai-result-pane--more-below');
    });

    it('keeps a finished result where it is when content growth also grows the scroll area', async () => {
      await mountScrollArea(details(false, 25), runState('done'));
      ctx.container.querySelector('details')!.open = true;
      scrollArea().style.height = '150px';
      await ctx.nextFrame();

      expect(scrollArea().scrollTop).toBe(0);
      expect(isInScrollView(ctx.container.querySelector('summary')!)).toBe(true);
    });

    it('keeps following a finished result when the scroll area itself is resized at its end', async () => {
      await mountScrollArea(lines(20), runState('done'));
      await scrollTo(scrollArea().scrollHeight);
      scrollArea().style.height = '60px';
      await ctx.nextFrame();

      expect(distanceToEnd()).toBe(0);
    });

    it('keeps watching the current scroll area when an earlier one disconnects', async () => {
      await mountScrollArea();
      const earlier = scrollArea();
      pane().insertAdjacentHTML('beforeend', `
        <div data-testid="current" data-ai-text-transform-pane-target="scroll" style="overflow: auto; height: 100px;"></div>`);
      await ctx.nextFrame();
      earlier.remove();
      await ctx.nextFrame();
      byTestId('current').innerHTML = lines(20);
      await ctx.nextFrame();

      expect(byTestId('current').scrollHeight - byTestId('current').scrollTop - byTestId('current').clientHeight).toBe(0);
    });

    it('follows output that grows without new nodes after the output was replaced', async () => {
      vi.spyOn(window, 'fetch').mockReturnValue(new Promise(() => {}));
      await mountScrollArea('', runState('generating'));
      byTestId('output').outerHTML = `<div data-testid="output">${lines(20)}${details(false, 10)}</div>`;
      await ctx.nextFrame();
      await scrollTo(scrollArea().scrollHeight);
      ctx.container.querySelector('details')!.open = true;
      await ctx.nextFrame();

      expect(distanceToEnd()).toBe(0);
    });

    it('keeps an upward scroll that new output overtakes before the scroll event', async () => {
      await mountScrollArea();
      await showLines(20);
      scrollArea().scrollTop = 50;
      byTestId('output').innerHTML = lines(30);
      await ctx.nextFrame();
      await showLines(40);

      expect(scrollArea().scrollTop).toBe(50);
    });

    it('follows again when new output overtakes the scroll event of reaching the end', async () => {
      await mountScrollArea();
      await showLines(20);
      await scrollTo(0);
      scrollArea().scrollTop = scrollArea().scrollHeight;
      byTestId('output').innerHTML = lines(30);
      await ctx.nextFrame();
      expect(distanceToEnd()).toBe(0);

      await showLines(40);
      expect(distanceToEnd()).toBe(0);
    });

    const mountErrorBanner = () => pane().insertAdjacentHTML('beforeend', `
      <div data-testid="error" data-ai-text-transform-pane-target="error" style="height: 20px;" hidden>
        <span data-ai-text-transform-pane-target="errorMessage"></span>
      </div>
      <form id="apply"></form>`);

    it('shows the error banner of a failed Replace outside the scroll area, leaving the reading position', async () => {
      mountErrorBanner();
      await mountScrollArea();
      await showLines(20);
      await scrollTo(100);
      document.getElementById('apply')!.dispatchEvent(new CustomEvent('turbo:submit-end', { bubbles: true, detail: { success: false } }));
      await ctx.nextFrame();

      expect(byTestId('error')).toBeVisible();
      expect(scrollArea()).not.toContainElement(byTestId('error'));
      expect(scrollArea().scrollTop).toBe(100);
    });

    it('shows the error banner outside the scroll area when polling gives up after the user scrolled up', async () => {
      vi.spyOn(window, 'fetch').mockResolvedValue(new Response(null, { status: 404 }));
      mountErrorBanner();
      await mountScrollArea('', runState('generating'));
      await showLines(20);
      await scrollTo(100);
      await vi.waitFor(() => expect(byTestId('error')).toBeVisible(), { timeout: 2000 });

      expect(scrollArea()).not.toContainElement(byTestId('error'));
      expect(scrollArea().scrollTop).toBe(100);
    });

    it('reveals a notice that arrives above followed output', async () => {
      await mountScrollArea();
      await showLines(20);
      scrollArea().innerHTML = `${banner('data-testid="notice" data-ai-text-transform-pane-target="notice"')}<div>${lines(20)}</div>`;
      await ctx.nextFrame();

      expect(isInScrollView(byTestId('notice'))).toBe(true);
    });

    it('keeps the reading position when a notice arrives after the user scrolled up', async () => {
      await mountScrollArea();
      await showLines(20);
      await scrollTo(100);
      scrollArea().innerHTML = `${banner('data-testid="notice" data-ai-text-transform-pane-target="notice"')}<div>${lines(20)}</div>`;
      await ctx.nextFrame();

      expect(scrollArea().scrollTop).toBe(100);
      expect(isInScrollView(byTestId('notice'))).toBe(false);
    });

    it('drops the mark once output shrinks to fit without removing nodes', async () => {
      await mountScrollArea(details(true, 20));
      expect(scrollArea()).toHaveClass('op-ai-result-pane--more-below');

      ctx.container.querySelector('details')!.open = false;
      await ctx.nextFrame();

      expect(scrollArea()).not.toHaveClass('op-ai-result-pane--more-below');
    });
  });

  describe('running', () => {
    const RUN = '9b2f6a8e-1c5d-4e7f-8a9b-0c1d2e3f4a5b';
    const REQUEST_ID = '5f0c1b9a-2d3e-4f50-8a6b-7c8d9e0f1a2b';
    const APPLY_FORM_ID = 'ai-text-transform-pane-apply';
    const POLL_URL = `/ai/text_transform_panes/${RUN}?request_id=${REQUEST_ID}&scope=document`;

    const errorBanner = () => ctx.screen.getByTestId('error-banner');
    const button = (name:string) => ctx.screen.getByRole('button', { name });

    function renderFooter(state:string, seq = 1):void {
      const buttons = state === 'generating'
        ? `<button type="submit" form="${CLOSE_FORM_ID}">Cancel</button>`
        : `<button type="submit" form="${CLOSE_FORM_ID}">Discard</button>
           <button type="submit" form="${APPLY_FORM_ID}">Replace</button>`;
      footer().innerHTML = `
        <span hidden data-ai-text-transform-pane-target="state" data-state="${state}" data-run="${RUN}"
              data-seq="${seq}" data-request-id="${REQUEST_ID}" data-poll-url="${POLL_URL}"></span>
        <form id="${CLOSE_FORM_ID}"></form>
        <form id="${APPLY_FORM_ID}"></form>
        ${buttons}`;
    }

    function footer():HTMLElement {
      return pane().querySelector<HTMLElement>('#footer')!;
    }

    async function mountRun(state:string, seq = 1):Promise<void> {
      pane().insertAdjacentHTML('beforeend', `
        <div data-testid="error-banner" hidden data-ai-text-transform-pane-target="error">
          <span data-ai-text-transform-pane-target="errorMessage"></span>
        </div>
        <div id="footer"></div>`);
      renderFooter(state, seq);
      await ctx.nextFrame();
    }

    async function settle():Promise<void> {
      await vi.advanceTimersByTimeAsync(0);
      await ctx.nextFrame();
    }

    let poll:Mock<(url:URL) => Promise<Response>>;
    let fetchSpy:MockInstance<typeof window.fetch>;

    // Firefox reads a real body in a later task, which the fake timers do not wait for.
    function answer(html = '', status = 200):Promise<Response> {
      const response = new Response(null, { status });
      vi.spyOn(response, 'text').mockResolvedValue(html);
      return Promise.resolve(response);
    }

    function appendStream(id:string):string {
      return `<turbo-stream action="append" target="stream-target"><template><p id="${id}"></p></template></turbo-stream>`;
    }

    function polledUrls():URL[] {
      return poll.mock.calls.map(([url]) => url);
    }

    function submit(eventName:string, formId:string, detail:object = {}):void {
      document.getElementById(formId)!.dispatchEvent(new CustomEvent(eventName, { bubbles: true, detail }));
    }

    function dispatchAccepted(requestId = REQUEST_ID):void {
      document.dispatchEvent(new CustomEvent('op-dispatched:ai-text-transform:accepted', { detail: { requestId } }));
    }

    function dispatchApplied(ok:boolean, requestId = REQUEST_ID):void {
      window.dispatchEvent(new CustomEvent('op:ai-text-transform:applied', { detail: { requestId, ok } }));
    }

    beforeEach(() => {
      vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout'] });
      poll = vi.fn<(url:URL) => Promise<Response>>(() => answer());
      fetchSpy = vi.spyOn(window, 'fetch').mockImplementation((input, init) => (
        init?.method === 'POST'
          ? Promise.resolve(new Response(null, { status: 204 }))
          : poll(input as URL)
      ));
      const element = wrapper()!;
      element.dataset.aiTextTransformPaneEditorGoneValue = 'Editor gone';
      element.dataset.aiTextTransformPaneSelectionGoneValue = 'Selection gone';
      element.dataset.aiTextTransformPaneRequestFailedValue = 'Request failed';
      element.dataset.action += [
        ' op-dispatched:ai-text-transform:accepted@document->ai-text-transform-pane#accepted',
        'op:ai-text-transform:applied@window->ai-text-transform-pane#applied',
        'pagehide@window->ai-text-transform-pane#abandon',
        'turbo:before-stream-render@document->ai-text-transform-pane#rememberFocus',
      ].join(' ');
    });

    describe('polling', () => {
      it('asks for news after the last event and state it has seen', async () => {
        await mountRun('generating', 3);
        await vi.advanceTimersByTimeAsync(399);
        expect(poll).not.toHaveBeenCalled();

        await vi.advanceTimersByTimeAsync(1);

        const [url] = polledUrls();
        expect(url.pathname).toBe(`/ai/text_transform_panes/${RUN}`);
        expect(Object.fromEntries(url.searchParams))
          .toEqual({ request_id: REQUEST_ID, scope: 'document', after: '3', state: 'generating' });
        expect(fetchSpy.mock.calls[0][1])
          .toMatchObject({ headers: { Accept: 'text/vnd.turbo-stream.html' }, credentials: 'same-origin' });
      });

      it('backs off while nothing changes, up to one second', async () => {
        await mountRun('generating');

        for (const delay of [400, 600, 900, 1000, 1000]) {
          const calls = poll.mock.calls.length;
          await vi.advanceTimersByTimeAsync(delay - 1);
          expect(poll).toHaveBeenCalledTimes(calls);
          await vi.advanceTimersByTimeAsync(1);
          expect(poll).toHaveBeenCalledTimes(calls + 1);
        }
      });

      it('renders the answer and polls quickly again after news', async () => {
        document.body.insertAdjacentHTML('beforeend', '<div id="stream-target"></div>');
        poll.mockImplementationOnce(() => {
          renderFooter('generating', 5);
          return answer(appendStream('news'));
        });
        await mountRun('generating');

        await vi.advanceTimersByTimeAsync(400);
        await settle();
        await vi.advanceTimersByTimeAsync(400);

        expect(document.getElementById('news')).not.toBeNull();
        expect(poll).toHaveBeenCalledTimes(2);
        expect(polledUrls()[1].searchParams.get('after')).toBe('5');
        document.getElementById('stream-target')!.remove();
      });

      it('polls every five seconds while the page is hidden', async () => {
        vi.spyOn(document, 'hidden', 'get').mockReturnValue(true);
        await mountRun('generating');

        await vi.advanceTimersByTimeAsync(4999);
        expect(poll).not.toHaveBeenCalled();
        await vi.advanceTimersByTimeAsync(1);
        expect(poll).toHaveBeenCalledTimes(1);
      });

      it('never polls a finished pane', async () => {
        await mountRun('done');

        await vi.advanceTimersByTimeAsync(10000);

        expect(poll).not.toHaveBeenCalled();
      });

      it('stops once the run is no longer generating', async () => {
        poll.mockImplementationOnce(() => {
          renderFooter('done', 2);
          return answer('<!-- news -->');
        });
        await mountRun('generating');

        await vi.advanceTimersByTimeAsync(400);
        await settle();
        await vi.advanceTimersByTimeAsync(10000);

        expect(poll).toHaveBeenCalledTimes(1);
      });

      it('does not start a second poll while one is in flight', async () => {
        let respond:(response:Response) => void = () => undefined;
        poll.mockImplementationOnce(() => new Promise((resolve) => { respond = resolve; }));
        await mountRun('generating');

        await vi.advanceTimersByTimeAsync(400);
        renderFooter('generating', 2);
        await settle();
        await vi.advanceTimersByTimeAsync(2000);
        expect(poll).toHaveBeenCalledTimes(1);

        respond(new Response(''));
        await settle();
        await vi.advanceTimersByTimeAsync(600);
        expect(poll).toHaveBeenCalledTimes(2);
      });

      it('drops a late answer once its pane is gone, so it cannot render into the next pane', async () => {
        document.body.insertAdjacentHTML('beforeend', '<div id="stream-target"></div>');
        let respond:(response:Response) => void = () => undefined;
        poll.mockImplementationOnce(() => new Promise((resolve) => { respond = resolve; }));
        await mountRun('generating');

        await vi.advanceTimersByTimeAsync(400);
        wrapper()!.remove();
        await ctx.nextFrame();
        respond(new Response(appendStream('late')));
        await settle();
        await vi.advanceTimersByTimeAsync(10000);

        expect(document.getElementById('late')).toBeNull();
        expect(poll).toHaveBeenCalledTimes(1);
        document.getElementById('stream-target')!.remove();
      });

      it('retries network errors and server errors with a growing delay', async () => {
        poll
          .mockRejectedValueOnce(new TypeError('Failed to fetch'))
          .mockImplementationOnce(() => answer('', 503));
        await mountRun('generating');

        await vi.advanceTimersByTimeAsync(400);
        await vi.advanceTimersByTimeAsync(999);
        expect(poll).toHaveBeenCalledTimes(1);
        await vi.advanceTimersByTimeAsync(1);
        expect(poll).toHaveBeenCalledTimes(2);
        await vi.advanceTimersByTimeAsync(2000);
        expect(poll).toHaveBeenCalledTimes(3);

        expect(errorBanner()).not.toBeVisible();
      });

      it('gives up with the error banner after five failed retries', async () => {
        poll.mockImplementation(() => answer('', 502));
        await mountRun('generating');

        await vi.advanceTimersByTimeAsync(400 + 1000 + 2000 + 4000 + 5000 + 5000);
        await vi.advanceTimersByTimeAsync(20000);

        expect(poll).toHaveBeenCalledTimes(6);
        expect(errorBanner()).toBeVisible();
        expect(errorBanner()).toHaveTextContent('Request failed');
      });

      it('stops at once with the error banner when the run is not found', async () => {
        poll.mockImplementationOnce(() => answer('', 404));
        await mountRun('generating');

        await vi.advanceTimersByTimeAsync(400);
        await vi.advanceTimersByTimeAsync(10000);

        expect(poll).toHaveBeenCalledTimes(1);
        expect(errorBanner()).toBeVisible();
      });
    });

    describe('submitting', () => {
      it('disables Replace while its request is in flight and for good once it succeeded', async () => {
        await mountRun('done');

        submit('turbo:submit-start', APPLY_FORM_ID);
        expect(button('Replace')).toBeDisabled();

        // Turbo enables its submitter again right before the end event.
        (button('Replace') as HTMLButtonElement).disabled = false;
        submit('turbo:submit-end', APPLY_FORM_ID, { success: true });
        expect(button('Replace')).toBeDisabled();
      });

      it('enables Replace again and shows the error banner when its request fails', async () => {
        await mountRun('done');

        submit('turbo:submit-start', APPLY_FORM_ID);
        submit('turbo:submit-end', APPLY_FORM_ID, { success: false });

        expect(button('Replace')).toBeEnabled();
        expect(errorBanner()).toHaveTextContent('Request failed');
      });
    });

    describe('waiting for the editor after Replace', () => {
      beforeEach(async () => {
        await mountRun('done');
      });

      it('removes the pane once the editor applied the text', () => {
        const removedPane = pane();
        dispatchAccepted();
        dispatchApplied(true);

        expect(removedPane).not.toBeInTheDocument();
      });

      it('tells the user when the selection is gone', async () => {
        dispatchAccepted();
        dispatchApplied(false);
        await vi.advanceTimersByTimeAsync(1000);

        expect(errorBanner()).toHaveTextContent('Selection gone');
      });

      it('keeps the editor answer when it arrives before the pane saw the event', async () => {
        dispatchApplied(false);
        dispatchAccepted();
        await vi.advanceTimersByTimeAsync(1000);

        expect(errorBanner()).toHaveTextContent('Selection gone');
      });

      it('tells the user when no editor answers', async () => {
        dispatchAccepted();
        await vi.advanceTimersByTimeAsync(299);
        expect(errorBanner()).not.toBeVisible();

        await vi.advanceTimersByTimeAsync(1);
        expect(errorBanner()).toHaveTextContent('Editor gone');
      });

      it('ignores the events of other requests', async () => {
        dispatchAccepted('other');
        dispatchApplied(true, 'other');
        await vi.advanceTimersByTimeAsync(1000);

        expect(pane()).toBeInTheDocument();
        expect(errorBanner()).not.toBeVisible();
      });
    });

    describe('cancelling an abandoned run', () => {
      function cancelCalls() {
        return fetchSpy.mock.calls.filter(([url]) => url === `/ai/text_transform_panes/${RUN}/cancel`);
      }

      it('cancels a generating run when the pane disappears', async () => {
        await mountRun('generating');

        wrapper()!.remove();
        await ctx.nextFrame();

        expect(cancelCalls()).toHaveLength(1);
        expect(cancelCalls()[0][1]).toMatchObject({ method: 'POST', keepalive: true, credentials: 'same-origin' });
      });

      it('cancels a generating run once when the page is left', async () => {
        await mountRun('generating');

        window.dispatchEvent(new Event('pagehide'));
        wrapper()!.remove();
        await ctx.nextFrame();

        expect(cancelCalls()).toHaveLength(1);
      });

      it('keeps the run when the page goes into the back/forward cache', async () => {
        await mountRun('generating');

        window.dispatchEvent(new PageTransitionEvent('pagehide', { persisted: true }));

        expect(cancelCalls()).toHaveLength(0);
      });

      it('leaves cancelling to the close request', async () => {
        await mountRun('generating');

        submit('turbo:submit-start', CLOSE_FORM_ID);
        wrapper()!.remove();
        await ctx.nextFrame();

        expect(cancelCalls()).toHaveLength(0);
      });

      it('cancels when a failed close request removed the pane', async () => {
        await mountRun('generating');

        submit('turbo:submit-start', CLOSE_FORM_ID);
        submit('turbo:submit-end', CLOSE_FORM_ID, { success: false });
        await ctx.nextFrame();

        expect(cancelCalls()).toHaveLength(1);
      });

      it('does not cancel a finished run', async () => {
        await mountRun('done');

        wrapper()!.remove();
        await ctx.nextFrame();

        expect(cancelCalls()).toHaveLength(0);
      });
    });

    it('keeps the focus on the same footer button when a poll replaces the footer', async () => {
      await mountRun('generating');
      button('Cancel').focus();

      const stream = document.createElement('turbo-stream');
      stream.setAttribute('target', 'footer');
      document.body.append(stream);
      stream.dispatchEvent(new CustomEvent('turbo:before-stream-render', { bubbles: true }));
      stream.remove();
      renderFooter('generating', 2);
      await settle();

      expect(button('Cancel')).toHaveFocus();
    });

    describe('instructions', () => {
      const RUN_FORM_ID = 'ai-text-transform-pane-run';
      const STOP_FORM_ID = 'ai-text-transform-pane-stop';
      const fieldActions = [
        'input->ai-text-transform-pane#instructionChanged',
        'keydown.ctrl+enter->ai-text-transform-pane#runInstruction',
        'keydown.meta+enter->ai-text-transform-pane#runInstruction',
      ].join(' ');

      const runForm = (value = '') => `
        <form id="${RUN_FORM_ID}">
          <textarea name="instruction" aria-label="Instruction" data-ai-text-transform-pane-target="instructionField"
                    data-action="${fieldActions}">${value}</textarea>
        </form>`;
      const field = () => ctx.screen.getByRole<HTMLTextAreaElement>('textbox', { name: 'Instruction' });
      const runButton = () => ctx.screen.getByRole('button', { name: 'Run' });

      async function mountComposing(value = ''):Promise<void> {
        pane().insertAdjacentHTML('beforeend', `
          <div data-testid="error-banner" hidden data-ai-text-transform-pane-target="error">
            <span data-ai-text-transform-pane-target="errorMessage"></span>
          </div>
          ${runForm(value)}
          <div id="footer">
            <span hidden data-ai-text-transform-pane-target="state" data-state="composing" data-run=""
                  data-seq="0" data-request-id="${REQUEST_ID}" data-poll-url=""></span>
            <form id="${CLOSE_FORM_ID}"></form>
            <button type="submit" form="${CLOSE_FORM_ID}">Cancel</button>
            <button type="submit" form="${RUN_FORM_ID}">Run</button>
          </div>`);
        await ctx.nextFrame();
      }

      async function mountDone():Promise<void> {
        pane().insertAdjacentHTML('beforeend', `
          <div data-testid="error-banner" hidden data-ai-text-transform-pane-target="error">
            <span data-ai-text-transform-pane-target="errorMessage"></span>
          </div>
          <div data-ai-text-transform-pane-target="viewingOnly">
            <p>Fix the grammar.</p>
            <button type="button" data-ai-text-transform-pane-target="editButton"
                    data-action="click->ai-text-transform-pane#edit">Edit</button>
          </div>
          <div hidden data-ai-text-transform-pane-target="editingOnly">${runForm('Fix the grammar.')}</div>
          <div data-testid="output" data-ai-text-transform-pane-target="output">Login works.</div>
          <div id="footer">
            <span hidden data-ai-text-transform-pane-target="state" data-state="done" data-run="${RUN}"
                  data-seq="1" data-request-id="${REQUEST_ID}" data-poll-url="${POLL_URL}"></span>
            <form id="${CLOSE_FORM_ID}"></form>
            <form id="${APPLY_FORM_ID}"></form>
            <span data-ai-text-transform-pane-target="viewingOnly">
              <button type="submit" form="${CLOSE_FORM_ID}">Discard</button>
              <button type="submit" form="${APPLY_FORM_ID}">Replace</button>
            </span>
            <span hidden data-ai-text-transform-pane-target="editingOnly">
              <button type="button" data-action="click->ai-text-transform-pane#cancelEdit">Cancel</button>
              <button type="submit" form="${RUN_FORM_ID}">Run</button>
            </span>
          </div>`);
        await ctx.nextFrame();
      }

      it('focuses the instruction field while composing', async () => {
        await mountComposing();

        expect(field()).toHaveFocus();
      });

      it('enables Run only while the instruction is not blank', async () => {
        await mountComposing();
        expect(runButton()).toBeDisabled();

        fireEvent.input(field(), { target: { value: 'Shorten this.' } });
        expect(runButton()).toBeEnabled();

        fireEvent.input(field(), { target: { value: '   ' } });
        expect(runButton()).toBeDisabled();
      });

      it('runs the instruction with Ctrl+Enter and Cmd+Enter, but not while it is blank', async () => {
        await mountComposing();
        const form = document.getElementById(RUN_FORM_ID) as HTMLFormElement;
        const requestSubmit = vi.spyOn(form, 'requestSubmit').mockImplementation(() => undefined);

        fireEvent.keyDown(field(), { key: 'Enter', ctrlKey: true });
        expect(requestSubmit).not.toHaveBeenCalled();

        field().value = 'Shorten this.';
        fireEvent.keyDown(field(), { key: 'Enter', ctrlKey: true });
        fireEvent.keyDown(field(), { key: 'Enter', metaKey: true });
        expect(requestSubmit).toHaveBeenCalledTimes(2);
      });

      it('makes the instruction read-only while it is sent and editable again when that fails', async () => {
        await mountComposing('Shorten this.');

        submit('turbo:submit-start', RUN_FORM_ID);
        expect(field().readOnly).toBe(true);
        expect(runButton()).toBeDisabled();

        submit('turbo:submit-end', RUN_FORM_ID, { success: false, fetchResponse: { statusCode: 500 } });
        expect(field().readOnly).toBe(false);
        expect(runButton()).toBeEnabled();
        expect(errorBanner()).toHaveTextContent('Request failed');
      });

      it('says that the result expired when the earlier run is gone', async () => {
        wrapper()!.dataset.aiTextTransformPaneExpiredValue = 'Result expired';
        await mountComposing('Shorten this.');

        submit('turbo:submit-start', RUN_FORM_ID);
        submit('turbo:submit-end', RUN_FORM_ID, { success: false, fetchResponse: { statusCode: 404 } });

        expect(errorBanner()).toHaveTextContent('Result expired');
      });

      it('edits the instruction below a dimmed previous result and cancels the edit', async () => {
        await mountDone();

        fireEvent.click(button('Edit'));
        expect(field()).toBeVisible();
        expect(field()).toHaveFocus();
        expect(byTestId('output')).toHaveClass('op-ai-result-pane--previous');
        expect(ctx.screen.queryByRole('button', { name: 'Replace' })).toBeNull();

        fireEvent.input(field(), { target: { value: 'Make it friendly.' } });
        fireEvent.click(button('Cancel'));

        expect(button('Replace')).toBeVisible();
        expect(byTestId('output')).not.toHaveClass('op-ai-result-pane--previous');
        expect(button('Edit')).toHaveFocus();
        fireEvent.click(button('Edit'));
        expect(field().value).toBe('Fix the grammar.');
      });

      it('leaves the edit with Escape instead of closing the pane', async () => {
        await mountDone();
        const closeForm = document.getElementById(CLOSE_FORM_ID) as HTMLFormElement;
        const requestSubmit = vi.spyOn(closeForm, 'requestSubmit').mockImplementation(() => undefined);

        fireEvent.click(button('Edit'));
        fireEvent.keyDown(field(), { key: 'Escape' });

        expect(requestSubmit).not.toHaveBeenCalled();
        expect(button('Replace')).toBeVisible();

        pressEscape();
        expect(requestSubmit).toHaveBeenCalledTimes(1);
      });

      it('drops the answer to a poll that was in flight when a run was stopped', async () => {
        await mountRun('generating');
        footer().insertAdjacentHTML('beforeend', `<form id="${STOP_FORM_ID}"></form>`);
        let resolvePoll:(response:Response) => void = () => undefined;
        poll.mockImplementationOnce(() => new Promise((resolve) => { resolvePoll = resolve; }));
        pane().insertAdjacentHTML('beforeend', '<div id="stream-target"></div>');

        await vi.advanceTimersByTimeAsync(400);
        submit('turbo:submit-start', STOP_FORM_ID);
        const response = new Response(null, { status: 200 });
        vi.spyOn(response, 'text').mockResolvedValue(appendStream('late'));
        resolvePoll(response);
        await settle();

        expect(document.getElementById('late')).toBeNull();
        await vi.advanceTimersByTimeAsync(5000);
        expect(poll).toHaveBeenCalledTimes(1);
      });
    });
  });
});

describe('AiTextTransformPaneController inside a modal dialog', () => {
  let ctx:StimulusTestContext;

  const PANE_HTML = `
<div id="ai-pane" data-controller="ai-text-transform-pane"
     data-ai-text-transform-pane-close-form-value="ai-pane-close"
     data-action="keydown.esc->ai-text-transform-pane#close">
  <div data-ai-text-transform-pane-target="pane" role="dialog" aria-label="AI result" tabindex="-1"
       style="position: fixed; top: 40px; right: 16px; width: 340px; height: 260px;">
    <button type="button">Replace</button>
  </div>
</div>`;

  const dialog = () => ctx.container.querySelector('dialog')!;
  const panes = () => document.querySelectorAll<HTMLElement>('#ai-pane');
  const pane = () => document.querySelector<HTMLElement>('[data-ai-text-transform-pane-target="pane"]')!;

  async function mountPane():Promise<void> {
    ctx.appendHTML(PANE_HTML);
    await ctx.nextFrame();
    await ctx.nextFrame();
  }

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'ai-text-transform-pane': AiTextTransformPaneController } });
    ctx.appendHTML('<dialog><input aria-label="Editor"></dialog>');
    dialog().showModal();
    ctx.screen.getByRole('textbox', { name: 'Editor', hidden: true }).focus();
  });

  afterEach(() => {
    ctx.dispose();
  });

  it('moves into the open dialog and shows above it, interactive and focused', async () => {
    await mountPane();

    expect(dialog()).toContainElement(panes()[0]);
    expect(pane()).toHaveAttribute('popover', 'manual');
    expect(pane().matches(':popover-open')).toBe(true);
    expect(pane()).toHaveFocus();

    const { left, top, width, height } = pane().getBoundingClientRect();
    expect(pane()).toContainElement(document.elementFromPoint(left + width / 2, top + height / 2) as HTMLElement);
  });

  it('replaces an older pane already in the dialog', async () => {
    await mountPane();
    await mountPane();

    expect(panes()).toHaveLength(1);
    expect(dialog()).toContainElement(panes()[0]);
  });

  it('cancels the Escape keydown so the dialog stays open', async () => {
    await mountPane();
    pane().focus();

    const event = new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true });
    pane().dispatchEvent(event);

    expect(event.defaultPrevented).toBe(true);
    expect(dialog().open).toBe(true);
  });

  it('replaces an older pane left in another dialog', async () => {
    await mountPane();
    ctx.appendHTML('<dialog id="nested"><input aria-label="Nested editor"></dialog>');
    const nested = document.getElementById('nested') as HTMLDialogElement;
    nested.showModal();
    ctx.screen.getByRole('textbox', { name: 'Nested editor', hidden: true }).focus();

    await mountPane();

    expect(panes()).toHaveLength(1);
    expect(nested).toContainElement(panes()[0]);
  });

  it('stays out of a dialog that is open but not modal', async () => {
    dialog().close();
    dialog().show();

    await mountPane();

    expect(panes()[0].parentElement).toBe(ctx.container);
    expect(pane()).not.toHaveAttribute('popover');
  });

  it('closes through its close form when the dialog closes', async () => {
    await mountPane();
    ctx.appendHTML('<form id="ai-pane-close"></form>');
    const form = document.getElementById('ai-pane-close') as HTMLFormElement;
    const submit = vi.spyOn(form, 'requestSubmit').mockImplementation(() => undefined);

    dialog().close();
    await ctx.nextFrame();

    expect(submit).toHaveBeenCalled();
    expect(pane().matches(':popover-open')).toBe(false);
  });

  it('goes away when the dialog closes', async () => {
    await mountPane();

    dialog().close();
    await ctx.nextFrame();

    expect(panes()).toHaveLength(0);
  });

  it('stays in place without a popover when no dialog is open', async () => {
    dialog().close();
    dialog().remove();

    await mountPane();

    expect(panes()[0].parentElement).toBe(ctx.container);
    expect(pane()).not.toHaveAttribute('popover');
  });
});
