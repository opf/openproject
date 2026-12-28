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

import moment from 'moment';
import { SchemaCacheService } from 'core-app/core/schemas/schema-cache.service';
import { DisplayFieldService } from 'core-app/shared/components/fields/display/display-field.service';
import { TextDisplayField } from 'core-app/shared/components/fields/display/field-types/text-display-field.module';
import { WorkPackageViewTimelineService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-timeline.service';
import { WorkPackageViewBaselineService } from 'core-app/features/work-packages/routing/wp-view-base/view-services/wp-view-baseline.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { WorkPackageChangeset } from 'core-app/features/work-packages/components/wp-edit/work-package-changeset';
import { buildWorkPackage } from '../../../wp-fast-table/testing/work-package-fixture';
import { configureTimelineTesting, mountTimeline } from '../testing/timeline-harness';
import { RenderInfo, TimelineViewParameters } from '../wp-timeline';
import { TimelineCellRenderer } from './timeline-cell-renderer';

describe('TimelineCellRenderer', () => {
  let mount:ReturnType<typeof mountTimeline>;
  let renderer:TimelineCellRenderer;

  beforeEach(async () => {
    await configureTimelineTesting();
    mount = mountTimeline();
    mount.finishDays();
    renderer = new TimelineCellRenderer(mount.injector, mount.controller);
  });

  afterEach(() => {
    vi.restoreAllMocks();
    mount?.destroy();
  });

  function info(attributes:Record<string, unknown> = {}):RenderInfo {
    const workPackage = buildWorkPackage({ id: '1', attributes: {
      injector: mount.injector, type: { id: '1', name: 'Task' }, isLeaf: true,
      startDate: '2026-11-02', dueDate: '2026-11-04',
      ignoreNonWorkingDays: true, ...attributes,
    } });
    const viewParams = new TimelineViewParameters();
    viewParams.dateDisplayStart = moment('2026-11-01');
    viewParams.dateDisplayEnd = moment('2026-11-30');
    return { workPackage, change: new WorkPackageChangeset(workPackage), viewParams };
  }

  it.each([
    [true, true, true, true],
    [false, true, true, false],
    [true, false, true, false],
    [true, true, false, false],
  ])('permits date movement with start writable %s, finish writable %s and editable %s', (start, due, editable, permitted) => {
    const schemaCache = mount.injector.get(SchemaCacheService);
    const schema = Object.assign(schemaCache.of(info().workPackage), {
      startDate: { writable: start },
      dueDate: { writable: due },
      isAttributeEditable: () => editable,
    });
    vi.spyOn(schemaCache, 'of').mockReturnValue(schema);

    expect(renderer.canMoveDates(info().workPackage)).toBe(permitted);
  });

  it('renders configured labels and clears a label when it is disabled', () => {
    mount.injector.get(DisplayFieldService).addFieldType(TextDisplayField, 'text', ['String']);
    const timeline = mount.injector.get(WorkPackageViewTimelineService);
    timeline.updateLabels({ left: 'subject', right: '', farRight: '' });
    const renderInfo = info();
    const element = renderer.render(renderInfo);
    mount.side.appendChild(element);

    const labels = renderer.createAndAddLabels(renderInfo, element);

    expect(labels.left).toHaveTextContent('Work package 1');
    expect(labels.left).toHaveClass('not-empty');
    expect(labels.right).toBeEmptyDOMElement();

    timeline.updateLabels({ left: '', right: 'subject', farRight: '' });
    renderer.update(element, labels, renderInfo);

    expect(labels.left).toBeEmptyDOMElement();
    expect(labels.left).not.toHaveClass('not-empty');
    expect(labels.right).toHaveTextContent('Work package 1');
  });

  it('positions a dated bar across all of its calendar days', () => {
    const renderInfo = info();
    const element = renderer.render(renderInfo);
    mount.side.appendChild(element);

    expect(renderer.update(element, null, renderInfo)).toBe(true);

    expect(element.style.left).toBe('30px');
    expect(element.style.width).toBe('90px');
    expect(element.style.minWidth).toBe('30px');
    expect(element.style.visibility).toBe('visible');
  });

  it('hides an undated bar and shows it after dates are assigned', () => {
    const empty = info({ startDate: null, dueDate: null });
    const element = renderer.render(empty);
    mount.side.appendChild(element);

    renderer.update(element, null, empty);
    expect(element.style.visibility).toBe('hidden');

    renderer.update(element, null, info());
    expect(element.style.visibility).toBe('visible');
    expect(element.style.width).toBe('90px');
  });

  it('fades a finish-only bar towards its missing start', () => {
    const renderInfo = info({ startDate: null });
    const element = renderer.render(renderInfo);
    mount.side.appendChild(element);

    renderer.update(element, null, renderInfo);

    expect(element.style.left).toBe('90px');
    expect(element.style.width).toBe('30px');
    expect(element.querySelector<HTMLElement>('.timeline-element--bg')!.style.backgroundImage).toContain('linear-gradient');
  });

  it.each([
    ['2026-11-06', false],
    ['2026-11-07', true],
    ['2026-11-08', true],
  ])('identifies non-working date %s', (date, nonWorking) => {
    expect(renderer.cursorOrDatesAreNonWorking([moment(date)], info({ ignoreNonWorkingDays: false }))).toBe(nonWorking);
  });

  it('allows weekend dates when the work package ignores non-working days', () => {
    expect(renderer.cursorOrDatesAreNonWorking([moment('2026-11-07')], info())).toBe(false);
  });

  it('extends a two-day placeholder over the weekend', () => {
    const renderInfo = info({ duration: 'P2D', ignoreNonWorkingDays: false });
    const event = new MouseEvent('mousemove');
    Object.defineProperty(event, 'offsetX', { value: 150 });

    const placeholder = renderer.displayPlaceholderUnderCursor(event, renderInfo);

    expect(placeholder.style.left).toBe('150px');
    expect(placeholder.style.width).toBe('120px');
  });

  it('marks an automatically scheduled parent read-only', () => {
    const renderInfo = info({ isLeaf: false, scheduleManually: false });
    const element = renderer.render(renderInfo);
    mount.side.appendChild(element);

    renderer.update(element, null, renderInfo);
    expect(element.querySelector('.timeline-element--bg')).toHaveClass('-readonly');

    renderer.update(element, null, info({ isLeaf: false, scheduleManually: true }));
    expect(element.querySelector('.timeline-element--bg')).not.toHaveClass('-readonly');
  });

  describe('baseline bar', () => {
    function baselineTimestamp(attributes:Record<string, unknown>, exists = true) {
      return { $links: {}, _meta: { exists, matchesFilters: exists, timestamp: '' }, ...attributes };
    }

    function baselineInfo(timestamp:Record<string, unknown>|null, attributes:Record<string, unknown> = {}):RenderInfo {
      const renderInfo = info({
        ...attributes,
        attributesByTimestamp: timestamp ? [baselineTimestamp(timestamp)] : [],
      });
      // Widen the visible range so bars well before/after the current dates stay at positive pixels.
      renderInfo.viewParams.dateDisplayStart = moment('2026-10-01');
      renderInfo.viewParams.dateDisplayEnd = moment('2026-12-01');
      return renderInfo;
    }

    function activateBaseline() {
      vi.spyOn(mount.injector.get(WorkPackageViewBaselineService), 'isActive').mockReturnValue(true);
    }

    function stubTranslations(translations:Record<string, string>) {
      const i18n = mount.injector.get(I18nService);
      vi.spyOn(i18n, 't').mockImplementation((key:string, options:Record<string, unknown> = {}) => (translations[key] ?? key)
        .replace(/%\{(\w+)\}/g, (match, name) => (Object.hasOwn(options, name) ? String(options[name]) : match)));
    }

    it('does not draw a baseline bar while the baseline filter is inactive', () => {
      const renderInfo = baselineInfo({ startDate: '2026-10-10', dueDate: '2026-10-15' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBeNull();
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
    });

    it('does not draw a baseline bar when the work package did not exist at the baseline timestamp', () => {
      activateBaseline();
      const renderInfo = baselineInfo(null);
      renderInfo.workPackage.attributesByTimestamp = [baselineTimestamp({ startDate: '2026-10-10', dueDate: '2026-10-15' }, false)] as never;
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBeNull();
    });

    it('draws a baseline bar without a connector when it overlaps the current bar', () => {
      activateBaseline();
      stubTranslations({ 'js.work_packages.baseline.previous_dates_tooltip': 'Previous dates: %{start_date} - %{finish_date}' });
      const renderInfo = baselineInfo({ startDate: '2026-11-03', dueDate: '2026-11-06' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      const baselineBar = mount.side.querySelector<HTMLElement>('.baseline-bar')!;
      expect(baselineBar).not.toBeNull();
      expect(baselineBar.style.left).toBe(`${33 * 30}px`);
      expect(baselineBar.style.width).toBe(`${4 * 30}px`);

      const tooltip = mount.side.querySelector(`tool-tip[for="${baselineBar.id}"]`);
      expect(tooltip).not.toBeNull();
      expect(tooltip).toHaveTextContent(`Previous dates: ${moment('2026-11-03').format('L')} - ${moment('2026-11-06').format('L')}`);
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
    });

    it('formats the baseline tooltip dates in the user date format', () => {
      activateBaseline();
      stubTranslations({ 'js.work_packages.baseline.previous_dates_tooltip': 'Previous dates: %{start_date} - %{finish_date}' });
      const configuration = mount.injector.get(ConfigurationService);
      vi.spyOn(configuration, 'dateFormatPresent').mockReturnValue(true);
      vi.spyOn(configuration, 'dateFormat').mockReturnValue('DD.MM.YYYY');
      const renderInfo = baselineInfo({ startDate: '2026-11-03', dueDate: '2026-11-06' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      const baselineBar = mount.side.querySelector<HTMLElement>('.baseline-bar')!;
      const tooltip = mount.side.querySelector(`tool-tip[for="${baselineBar.id}"]`);
      expect(tooltip).toHaveTextContent('Previous dates: 03.11.2026 - 06.11.2026');
    });

    it('connects the baseline bar to the current bar when the baseline lies fully in the past', () => {
      activateBaseline();
      const renderInfo = baselineInfo({ startDate: '2026-10-10', dueDate: '2026-10-15' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      const baselineBar = mount.side.querySelector<HTMLElement>('.baseline-bar')!;
      expect(baselineBar.style.left).toBe(`${9 * 30}px`);
      expect(baselineBar.style.width).toBe(`${6 * 30}px`);

      const connector = mount.side.querySelector<HTMLElement>('.baseline-connector')!;
      expect(connector).not.toBeNull();
      expect(connector.style.left).toBe(`${15 * 30}px`);
      expect(connector.style.width).toBe(`${(32 - 15) * 30}px`);
    });

    it('connects the current bar to the baseline bar when the baseline lies fully in the future', () => {
      activateBaseline();
      const renderInfo = baselineInfo({ startDate: '2026-11-20', dueDate: '2026-11-25' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      const baselineBar = mount.side.querySelector<HTMLElement>('.baseline-bar')!;
      expect(baselineBar.style.left).toBe(`${50 * 30}px`);
      expect(baselineBar.style.width).toBe(`${6 * 30}px`);

      const connector = mount.side.querySelector<HTMLElement>('.baseline-connector')!;
      expect(connector).not.toBeNull();
      expect(connector.style.left).toBe(`${35 * 30}px`);
      expect(connector.style.width).toBe(`${(50 - 35) * 30}px`);
    });

    it('does not draw a connector when the baseline bar touches the current bar without a gap', () => {
      activateBaseline();
      const renderInfo = baselineInfo({ startDate: '2026-10-27', dueDate: '2026-11-01' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).not.toBeNull();
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
    });

    it('removes a stale baseline bar and connector once the baseline filter is deactivated', () => {
      const baselineService = mount.injector.get(WorkPackageViewBaselineService);
      const isActive = vi.spyOn(baselineService, 'isActive').mockReturnValue(true);
      const renderInfo = baselineInfo({ startDate: '2026-10-10', dueDate: '2026-10-15' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);
      expect(mount.side.querySelector('.baseline-bar')).not.toBeNull();
      expect(mount.side.querySelector('.baseline-connector')).not.toBeNull();
      expect(mount.side.querySelector('tool-tip')).not.toBeNull();

      isActive.mockReturnValue(false);
      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBeNull();
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
      expect(mount.side.querySelector('tool-tip')).toBeNull();
    });

    it('reuses the baseline bar and its tooltip across refreshes when nothing baseline-relevant changed', () => {
      activateBaseline();
      const renderInfo = baselineInfo({ startDate: '2026-10-10', dueDate: '2026-10-15' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);
      const baselineBar = mount.side.querySelector('.baseline-bar');
      const tooltip = mount.side.querySelector('tool-tip');

      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBe(baselineBar);
      expect(mount.side.querySelector('tool-tip')).toBe(tooltip);
      expect(mount.side.querySelectorAll('.baseline-bar')).toHaveLength(1);
      expect(mount.side.querySelectorAll('tool-tip')).toHaveLength(1);
    });

    it('repositions the connector on zoom even when the baseline dates are unchanged', () => {
      activateBaseline();
      const renderInfo = baselineInfo({ startDate: '2026-10-10', dueDate: '2026-10-15' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);
      const connector = mount.side.querySelector<HTMLElement>('.baseline-connector')!;
      const leftBeforeZoom = connector.style.left;
      const widthBeforeZoom = connector.style.width;

      renderInfo.viewParams.settings.zoomLevel = 'weeks';
      renderer.update(element, null, renderInfo);

      const connectorAfterZoom = mount.side.querySelector<HTMLElement>('.baseline-connector')!;
      expect(connectorAfterZoom).toBe(connector);
      expect(connectorAfterZoom.style.left).not.toBe(leftBeforeZoom);
      expect(connectorAfterZoom.style.width).not.toBe(widthBeforeZoom);
    });

    it('rebuilds the baseline bar when the baseline dates change', () => {
      activateBaseline();
      const renderInfo = baselineInfo({ startDate: '2026-10-10', dueDate: '2026-10-15' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);
      const baselineBar = mount.side.querySelector('.baseline-bar');

      const changedInfo = baselineInfo({ startDate: '2026-10-12', dueDate: '2026-10-15' });
      renderer.update(element, null, changedInfo);

      const updatedBar = mount.side.querySelector<HTMLElement>('.baseline-bar');
      expect(updatedBar).not.toBe(baselineBar);
      expect(mount.side.querySelectorAll('.baseline-bar')).toHaveLength(1);
      expect(updatedBar!.style.left).toBe(`${11 * 30}px`);
    });

    it('fades the baseline bar towards today when only a start date is present', () => {
      activateBaseline();
      stubTranslations({ 'js.work_packages.baseline.previous_dates_tooltip': 'Previous dates: %{start_date} - %{finish_date}' });
      const renderInfo = baselineInfo({ startDate: '2026-10-10', dueDate: null });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      const baselineBar = mount.side.querySelector<HTMLElement>('.baseline-bar')!;
      expect(baselineBar).not.toBeNull();
      expect(baselineBar.style.backgroundImage).toContain('linear-gradient');
      expect(baselineBar.style.left).toBe(`${9 * 30}px`);
      expect(parseFloat(baselineBar.style.width)).toBeGreaterThan(0);

      // The due date is genuinely missing (not just faded to today for display), so the
      // tooltip leaves that half blank instead of showing the substituted "today".
      const tooltip = mount.side.querySelector(`tool-tip[for="${baselineBar.id}"]`);
      expect(tooltip).toHaveTextContent(`Previous dates: ${moment('2026-10-10').format('L')} -`);
    });

    it('reuses the baseline bar across refreshes for a start-only baseline', () => {
      // The missing due date is faded towards moment() (now) on every render, a fresh
      // timestamp each time unless time is advanced between renders as done here - the
      // signature must not be built from that fallback value, or the bar would be torn
      // down and recreated on every refresh instead of reused.
      vi.useFakeTimers();
      activateBaseline();
      const renderInfo = baselineInfo({ startDate: '2026-10-10', dueDate: null });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);
      const baselineBar = mount.side.querySelector('.baseline-bar');
      const tooltip = mount.side.querySelector('tool-tip');

      vi.advanceTimersByTime(1000);
      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBe(baselineBar);
      expect(mount.side.querySelector('tool-tip')).toBe(tooltip);
      expect(mount.side.querySelectorAll('.baseline-bar')).toHaveLength(1);
      vi.useRealTimers();
    });

    it('fades the baseline bar towards its missing start when only a due date is present', () => {
      activateBaseline();
      stubTranslations({ 'js.work_packages.baseline.previous_dates_tooltip': 'Previous dates: %{start_date} - %{finish_date}' });
      const renderInfo = baselineInfo({ startDate: null, dueDate: '2026-10-05' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      const baselineBar = mount.side.querySelector<HTMLElement>('.baseline-bar')!;
      expect(baselineBar.style.backgroundImage).toContain('linear-gradient');
      expect(baselineBar.style.left).toBe(`${4 * 30}px`);
      expect(baselineBar.style.width).toBe('30px');

      // The start date is genuinely missing, so the tooltip leaves that half blank instead
      // of showing the substituted due date used to draw a single-day bar.
      const tooltip = mount.side.querySelector(`tool-tip[for="${baselineBar.id}"]`);
      expect(tooltip).toHaveTextContent(`Previous dates: - ${moment('2026-10-05').format('L')}`);

      const connector = mount.side.querySelector<HTMLElement>('.baseline-connector')!;
      expect(connector).not.toBeNull();
      expect(connector.style.left).toBe(`${5 * 30}px`);
      expect(connector.style.width).toBe(`${(32 - 5) * 30}px`);
    });

    it('falls back to the current date for a field that did not change, instead of fading it', () => {
      activateBaseline();
      // startDate is omitted entirely, as the API only includes dates that changed since the
      // baseline; here only dueDate changed, so the baseline bar keeps the current start date.
      const renderInfo = baselineInfo({ dueDate: '2026-11-03' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      const baselineBar = mount.side.querySelector<HTMLElement>('.baseline-bar')!;
      expect(baselineBar).not.toBeNull();
      expect(baselineBar.style.backgroundImage).toBe('');
      expect(baselineBar.style.left).toBe(`${32 * 30}px`);
      expect(baselineBar.style.width).toBe(`${2 * 30}px`);
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
    });

    it('draws no baseline bar when the baseline dates are identical to the current dates', () => {
      activateBaseline();

      const renderInfo = baselineInfo({ startDate: '2026-11-02', dueDate: '2026-11-04' });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBeNull();
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
    });

    it('draws no baseline bar for an unchanged start-only work package', () => {
      activateBaseline();
      // Nothing changed since the baseline, so both keys are absent - the current due date is
      // also missing, same as at the baseline, but update() substitutes a "today" display
      // fallback for the fade-out, which must not be mistaken for a real difference.
      const renderInfo = baselineInfo({}, { dueDate: null });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBeNull();
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
    });

    it('draws no baseline bar for an unchanged finish-only work package', () => {
      activateBaseline();
      const renderInfo = baselineInfo({}, { startDate: null });
      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);

      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBeNull();
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
    });

    it('draws no baseline bar when neither date is set, at the baseline nor now', () => {
      activateBaseline();
      const renderInfo = baselineInfo({}, { startDate: null, dueDate: null });

      expect(renderer.getBaselineDates(renderInfo)).toBeNull();

      const element = renderer.render(renderInfo);
      mount.side.appendChild(element);
      renderer.update(element, null, renderInfo);

      expect(mount.side.querySelector('.baseline-bar')).toBeNull();
      expect(mount.side.querySelector('.baseline-connector')).toBeNull();
    });

    it('falls back to the baseline date when the work package was a milestone at the baseline', () => {
      activateBaseline();
      // startDate/dueDate are absent entirely (a Milestone snapshot never carries them, a Task
      // does), and date carries the historic value - this is what a Milestone-to-Task type
      // change looks like. The current work package (from info()'s defaults) has valid current
      // start/due dates, which must NOT leak into the baseline bar just because they're not NaN.
      const renderInfo = baselineInfo({ date: '2026-10-10' });

      const dates = renderer.getBaselineDates(renderInfo)!;

      expect(dates.start.format('YYYY-MM-DD')).toBe('2026-10-10');
      expect(dates.due.format('YYYY-MM-DD')).toBe('2026-10-10');
    });

    it('draws no baseline bar when the work package was a dateless milestone at the baseline', () => {
      activateBaseline();
      // The milestone genuinely had no date yet at the baseline timestamp - date is present
      // but null, distinct from startDate/dueDate being absent entirely above.
      const renderInfo = baselineInfo({ date: null });

      expect(renderer.getBaselineDates(renderInfo)).toBeNull();
    });
  });
});
