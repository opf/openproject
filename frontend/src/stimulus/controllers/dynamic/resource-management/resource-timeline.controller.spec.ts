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

import { vi, type MockInstance } from 'vitest';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import ResourceTimelineController from './resource-timeline.controller';

const EVENT_NAME = 'op-dispatched:resource-allocations:changed';

const IDENTIFIER = 'resource-management--resource-timeline';
const PREFIX = `data-${IDENTIFIER}`;

describe('ResourceTimelineController', () => {
  let ctx:StimulusTestContext;

  afterEach(() => {
    ctx.dispose();
    vi.restoreAllMocks();
  });

  describe('reloading on allocation changes', () => {
    // A stand-in for the FullCalendar instance. We stub `initializeCalendar` so no
    // real calendar is built (it would measure the DOM and fetch the feeds); the
    // controller's reload wiring only needs the refetch/destroy methods.
    const calendar = {
      destroy: vi.fn(),
      refetchEvents: vi.fn(),
      refetchResources: vi.fn(),
    };

    const mountTimeline = async ():Promise<void> => {
      ctx = await setupStimulusTest({ controllers: { [IDENTIFIER]: ResourceTimelineController } });

      ctx.appendHTML(`
        <div data-controller="${IDENTIFIER}" ${PREFIX}-reload-event-name-value="${EVENT_NAME}">
          <div ${PREFIX}-target="calendar"></div>
        </div>
      `);

      // connect() schedules the (stubbed) calendar init on the next animation frame.
      await ctx.nextFrame();
      await ctx.nextFrame();
    };

    beforeEach(() => {
      vi.clearAllMocks();
      vi.spyOn(ResourceTimelineController.prototype as unknown as { initializeCalendar:() => void }, 'initializeCalendar')
        .mockImplementation(function stubInitializeCalendar(this:{ calendar:unknown }) {
          this.calendar = calendar;
        });
    });

    it('refetches both feeds when the allocation-changed event fires', async () => {
      await mountTimeline();

      document.dispatchEvent(new CustomEvent(EVENT_NAME));

      expect(calendar.refetchResources).toHaveBeenCalledTimes(1);
      expect(calendar.refetchEvents).toHaveBeenCalledTimes(1);
    });

    it('stops refetching once the controller disconnects', async () => {
      await mountTimeline();
      ctx.container.querySelector('[data-controller]')?.removeAttribute('data-controller');
      await ctx.nextFrame();

      document.dispatchEvent(new CustomEvent(EVENT_NAME));

      expect(calendar.refetchResources).not.toHaveBeenCalled();
      expect(calendar.refetchEvents).not.toHaveBeenCalled();
    });
  });

  describe('the resources feed', () => {
    let fetchSpy:MockInstance<typeof fetch>;

    const requestsTo = (path:string):URL[] => fetchSpy.mock.calls
      .map(([input]) => new URL(input as string))
      .filter((url) => url.pathname === path);

    // Centering puts the span's start three days before the initial date, so the
    // ten-day view shows 2026-06-01 up to (exclusive) 2026-06-11.
    const mountCalendar = async (extraValues = ''):Promise<ResourceTimelineController> => {
      ctx = await setupStimulusTest({ controllers: { [IDENTIFIER]: ResourceTimelineController } });

      ctx.appendHTML(`
        <div data-controller="${IDENTIFIER}"
             ${PREFIX}-resources-url-value="/resources"
             ${PREFIX}-events-url-value="/events"
             ${PREFIX}-locale-value="en"
             ${PREFIX}-first-day-value="1"
             ${PREFIX}-initial-date-value="2026-06-04"
             ${PREFIX}-initial-view-value="resourceTimelineDays"
             ${extraValues}>
          <div ${PREFIX}-target="calendar"></div>
        </div>
      `);

      await vi.waitFor(() => expect(requestsTo('/resources')).toHaveLength(1));

      const element = ctx.container.querySelector(`[data-controller="${IDENTIFIER}"]`)!;
      return ctx.application.getControllerForElementAndIdentifier(element, IDENTIFIER) as ResourceTimelineController;
    };

    beforeEach(() => {
      fetchSpy = vi.spyOn(window, 'fetch')
        .mockImplementation(() => Promise.resolve(new Response(JSON.stringify({ resources: [], events: [] }))));
    });

    describe('when refetching resources on navigation', () => {
      const refetchValue = `${PREFIX}-refetch-resources-on-navigate-value="true"`;

      it('sends the visible range', async () => {
        await mountCalendar(refetchValue);

        const [request] = requestsTo('/resources');
        expect(request.searchParams.get('start')).toMatch(/^2026-06-01T/);
        expect(request.searchParams.get('end')).toMatch(/^2026-06-11T/);
      });

      it('refetches the resources for the new range when paging', async () => {
        const controller = await mountCalendar(refetchValue);

        controller.next();

        await vi.waitFor(() => expect(requestsTo('/resources')).toHaveLength(2));
        expect(requestsTo('/resources')[1].searchParams.get('start')).toMatch(/^2026-06-06T/);
      });
    });

    describe('when not refetching resources on navigation', () => {
      it('sends no range', async () => {
        await mountCalendar();

        const [request] = requestsTo('/resources');
        expect(request.searchParams.has('start')).toBe(false);
        expect(request.searchParams.has('end')).toBe(false);
      });

      it('keeps the resources when paging', async () => {
        const controller = await mountCalendar();
        const eventRequestsBefore = requestsTo('/events').length;

        controller.next();

        await vi.waitFor(() => expect(requestsTo('/events').length).toBeGreaterThan(eventRequestsBefore));
        expect(requestsTo('/resources')).toHaveLength(1);
      });
    });
  });
});
