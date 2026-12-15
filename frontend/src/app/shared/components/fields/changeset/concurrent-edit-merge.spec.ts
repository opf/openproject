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

import { HalResource } from 'core-app/features/hal/resources/hal-resource';
import {
  attributesChangedSince,
  attributesToCompare,
} from 'core-app/shared/components/fields/changeset/concurrent-edit-merge';

describe('concurrent edit merge', () => {
  const resource = (source:Record<string, unknown>) => ({ $source: source }) as unknown as HalResource;

  describe('attributesToCompare', () => {
    it('compares the changed attributes, project and type', () => {
      expect(attributesToCompare(['subject']).sort()).toEqual(['project', 'subject', 'type']);
    });

    it('adds the date attributes linked to a changed date', () => {
      expect(attributesToCompare(['dueDate'])).toEqual(expect.arrayContaining([
        'startDate', 'dueDate', 'date', 'duration', 'scheduleManually', 'ignoreNonWorkingDays', 'parent',
      ]));
    });

    it('adds the progress attributes linked to a changed status', () => {
      expect(attributesToCompare(['status'])).toEqual(expect.arrayContaining([
        'estimatedTime', 'remainingTime', 'percentageDone', 'status',
      ]));
      expect(attributesToCompare(['status'])).not.toContain('dueDate');
    });
  });

  describe('attributesChangedSince', () => {
    it('finds a changed plain value', () => {
      const original = resource({ subject: 'One', estimatedTime: 'PT1H' });
      const current = resource({ subject: 'One', estimatedTime: 'PT2H' });

      expect(attributesChangedSince(original, current, ['subject', 'estimatedTime'])).toEqual(['estimatedTime']);
    });

    it('compares links by their href only', () => {
      const original = resource({ _links: { assignee: { href: '/api/v3/users/1', title: 'Old name' } } });
      const renamed = resource({ _links: { assignee: { href: '/api/v3/users/1', title: 'New name' } } });
      const reassigned = resource({ _links: { assignee: { href: '/api/v3/users/2' } } });

      expect(attributesChangedSince(original, renamed, ['assignee'])).toEqual([]);
      expect(attributesChangedSince(original, reassigned, ['assignee'])).toEqual(['assignee']);
    });

    it('compares link arrays', () => {
      const original = resource({ _links: { labels: [{ href: '/api/v3/labels/1' }] } });
      const current = resource({ _links: { labels: [{ href: '/api/v3/labels/1' }, { href: '/api/v3/labels/2' }] } });

      expect(attributesChangedSince(original, current, ['labels'])).toEqual(['labels']);
    });

    it('compares formattable text by its raw value', () => {
      const original = resource({ description: { raw: 'Text', html: '<p>Text</p>' } });
      const rerendered = resource({ description: { raw: 'Text', html: '<p class="op-uc-p">Text</p>' } });
      const edited = resource({ description: { raw: 'Other text', html: '<p>Other text</p>' } });

      expect(attributesChangedSince(original, rerendered, ['description'])).toEqual([]);
      expect(attributesChangedSince(original, edited, ['description'])).toEqual(['description']);
    });

    it('treats a missing and a null value alike', () => {
      expect(attributesChangedSince(resource({}), resource({ dueDate: null }), ['dueDate'])).toEqual([]);
      expect(attributesChangedSince(resource({}), resource({ dueDate: '2026-12-15' }), ['dueDate'])).toEqual(['dueDate']);
    });
  });
});
