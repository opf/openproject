import { describe, it, expect } from 'vitest';
import {
  EMPTY_VALUE,
  findAttribute,
  formattedHtmlOf,
  formatAttributeValue,
  isPrincipal,
  linkedCollectionHref,
  listAttributes,
  principalsOf,
  sortByLabel,
  usesDateTimeSettings,
} from '../../../../../lib/components/Attribute/Shared/attributes';
import type { FormatOptions } from '../../../../../lib/components/Attribute/Shared/attributes';
import { WORK_PACKAGE_KEY_ALIASES } from '../../../../../lib/components/Attribute/WorkPackage/source';
import type { WorkPackage } from '../../../../../lib/openProjectTypes';
import {
  mockAttributeSchema,
  mockAttributeWorkPackage,
  mockMilestoneSchema,
  mockSpentUnits,
  SPENT_UNITS_HREF,
} from '../../../../mocks/workPackageAttributes';

const workPackage = mockAttributeWorkPackage as unknown as WorkPackage;
const options:FormatOptions = {
  timeZone: 'Europe/Berlin',
  locale: 'en',
  dateFormat: 'DD.MM.YYYY',
  timeFormat: 'HH:mm',
  yes: 'Yes',
  no: 'No',
  days: (count:number) => `${count} days`,
};

const spentUnits = findAttribute(mockAttributeSchema, 'Spent units')!;

function valueOf(reference:string) {
  return formatAttributeValue(workPackage, findAttribute(mockAttributeSchema, reference)!, options);
}

describe('sortByLabel', () => {
  const labeled = (...labels:string[]) => labels.map((label) => ({ ...findAttribute(mockAttributeSchema, 'subject')!, label }));
  const sorted = (locale:string, ...labels:string[]) => sortByLabel(labeled(...labels), locale).map(({ label }) => label);

  it('orders by label, whatever the case', () => {
    expect(sorted('en', 'Work', 'assignee', 'Status')).toEqual(['assignee', 'Status', 'Work']);
  });

  it('puts labels starting with a special character last', () => {
    expect(sorted('en', '#Story points', 'Work', '% Complete', '1st reviewer', '(Old) Budget', 'Assignee'))
      .toEqual(['1st reviewer', 'Assignee', 'Work', '(Old) Budget', '#Story points', '% Complete']);
  });

  it('orders the way the locale does', () => {
    expect(sorted('de', 'Zeit', 'Ärger', 'Status')).toEqual(['Ärger', 'Status', 'Zeit']);
    expect(sorted('sv', 'Zeit', 'Ärger', 'Status')).toEqual(['Status', 'Zeit', 'Ärger']);
  });

  it('orders numbers by their value', () => {
    expect(sorted('en', 'Field 10', 'Field 2')).toEqual(['Field 2', 'Field 10']);
  });

  it('leaves the given list as it was', () => {
    const attributes = listAttributes(mockAttributeSchema);
    const keys = attributes.map((attribute) => attribute.key);

    sortByLabel(attributes, 'en');

    expect(attributes.map((attribute) => attribute.key)).toEqual(keys);
  });
});

describe('listAttributes', () => {
  const attributes = listAttributes(mockAttributeSchema);

  it('lists what the schema offers, in schema order', () => {
    expect(attributes.map((attribute) => attribute.key)).toEqual([
      'subject', 'description', 'duration', 'startDate', 'dueDate', 'estimatedTime', 'percentageDone', 'createdAt',
      'assignee', 'responsible', 'type', 'status', 'priority', 'targetVersions',
      'customField1', 'customField2', 'customField3', 'customField4', 'customField5', 'costsByType',
    ]);
  });

  it('marks long text as a block', () => {
    const blocks = attributes.filter((attribute) => attribute.block).map((attribute) => attribute.key);
    expect(blocks).toEqual(['description', 'customField4']);
  });

  it('leaves out bookkeeping and derived fields', () => {
    const keys = attributes.map((attribute) => attribute.key);
    for (const hidden of ['lockVersion', 'id', 'scheduleManually', 'derivedStartDate', 'version']) {
      expect(keys).not.toContain(hidden);
    }
  });

  it('keeps the date of a milestone', () => {
    expect(listAttributes(mockMilestoneSchema).map((attribute) => attribute.key)).toEqual(['subject', 'date', 'status']);
  });

  it('references custom fields by name and other attributes by key', () => {
    expect(attributes.find((attribute) => attribute.key === 'customField1'))
      .toMatchObject({ reference: 'Content owner', label: 'Content owner', customField: true });
    expect(attributes.find((attribute) => attribute.key === 'status'))
      .toMatchObject({ reference: 'status', label: 'Status', customField: false });
  });
});

describe('findAttribute', () => {
  it('finds by name or key', () => {
    expect(findAttribute(mockAttributeSchema, 'Content owner')?.key).toBe('customField1');
    expect(findAttribute(mockAttributeSchema, 'customField1')?.key).toBe('customField1');
    expect(findAttribute(mockAttributeSchema, 'Finish date')?.key).toBe('dueDate');
    expect(findAttribute(mockAttributeSchema, 'status')?.key).toBe('status');
  });

  it('prefers a name over a key, as the macros do', () => {
    const schema = { ...mockAttributeSchema, customField9: { type: 'String', name: 'status' } };
    expect(findAttribute(schema, 'status')?.key).toBe('customField9');
  });

  it('prefers the first of several attributes with the same name, as the macros do', () => {
    const schema = { ...mockAttributeSchema, customField9: { type: 'String', name: 'Status' } };
    expect(findAttribute(schema, 'Status')?.key).toBe('status');
  });

  it('maps the deprecated version onto the target versions, as the macros do', () => {
    expect(findAttribute(mockAttributeSchema, 'version', WORK_PACKAGE_KEY_ALIASES)?.key).toBe('targetVersions');
    expect(findAttribute(mockAttributeSchema, 'Version', WORK_PACKAGE_KEY_ALIASES)?.key).toBe('targetVersions');
  });

  it('finds the date of a milestone by its start or finish date, as the macros do', () => {
    expect(findAttribute(mockMilestoneSchema, 'startDate', WORK_PACKAGE_KEY_ALIASES)?.key).toBe('date');
    expect(findAttribute(mockMilestoneSchema, 'dueDate', WORK_PACKAGE_KEY_ALIASES)?.key).toBe('date');
    expect(findAttribute(mockAttributeSchema, 'startDate', WORK_PACKAGE_KEY_ALIASES)?.key).toBe('startDate');
  });

  it('follows no alias it is not given', () => {
    expect(findAttribute(mockAttributeSchema, 'version')).toBeUndefined();
  });

  it('finds nothing the schema does not offer', () => {
    expect(findAttribute(mockAttributeSchema, 'Designer')).toBeUndefined();
    expect(findAttribute(mockAttributeSchema, 'lockVersion')).toBeUndefined();
  });
});

describe('formattedHtmlOf', () => {
  it('gives the long text as OpenProject rendered it', () => {
    expect(formattedHtmlOf(workPackage, findAttribute(mockAttributeSchema, 'description')!))
      .toBe('<p>Kick-off <strong>notes</strong></p>');
  });

  it('gives nothing for an empty long text or another attribute', () => {
    expect(formattedHtmlOf(workPackage, findAttribute(mockAttributeSchema, 'Notes')!)).toBe('');
    expect(formattedHtmlOf(workPackage, findAttribute(mockAttributeSchema, 'subject')!)).toBe('');
  });
});

describe('formatAttributeValue', () => {
  it('shows linked resources by their title', () => {
    expect(valueOf('status')).toBe('In progress');
    expect(valueOf('assignee')).toBe('Mira Hofmann');
  });

  it('joins several linked resources', () => {
    expect(valueOf('targetVersions')).toBe('16.5, 16.6');
    expect(valueOf('Content owner')).toBe('Jean Cérien, Hugo Martins');
  });

  it('shows an empty link as empty', () => {
    expect(valueOf('responsible')).toBe(EMPTY_VALUE);
  });

  it('formats dates in the date format of the user', () => {
    expect(valueOf('startDate')).toBe('14.09.2026');
  });

  it('formats dates without shifting them in any time zone', () => {
    const attribute = findAttribute(mockAttributeSchema, 'startDate')!;

    expect(formatAttributeValue(workPackage, attribute, { ...options, timeZone: 'Pacific/Pago_Pago' })).toBe('14.09.2026');
  });

  it('formats date times in the formats and time zone of the user', () => {
    expect(valueOf('createdAt')).toBe('01.09.2026 10:30');
  });

  it('formats dates in the format of the language when the user chose none', () => {
    const attribute = findAttribute(mockAttributeSchema, 'createdAt')!;
    const unset = { ...options, locale: 'en-US', dateFormat: null, timeFormat: null };

    expect(formatAttributeValue(workPackage, attribute, unset)).toBe('9/1/2026 10:30 AM');
  });

  it('shows what is no date as it is', () => {
    const attribute = findAttribute(mockAttributeSchema, 'startDate')!;

    expect(formatAttributeValue({ ...workPackage, startDate: 'someday' } as WorkPackage, attribute, options)).toBe('someday');
  });

  it('formats work in hours and duration in days', () => {
    expect(valueOf('estimatedTime')).toBe('24.5 h');
    expect(valueOf('duration')).toBe('5 days');
  });

  it('formats work in hours however the API folds it into days', () => {
    const attribute = findAttribute(mockAttributeSchema, 'estimatedTime')!;
    const work = (estimatedTime:string) =>
      formatAttributeValue({ ...workPackage, estimatedTime } as WorkPackage, attribute, options);

    expect(work('P1D')).toBe('24 h');
    expect(work('P2DT2H')).toBe('50 h');
    expect(work('PT0S')).toBe('0 h');
  });

  it('formats numbers, percentages and booleans', () => {
    expect(valueOf('Budget share')).toBe('0.25');
    expect(valueOf('percentageDone')).toBe('40%');
    expect(valueOf('Approved')).toBe('Yes');
  });

  it('shows missing values as empty', () => {
    expect(valueOf('dueDate')).toBe(EMPTY_VALUE);
    expect(valueOf('Department')).toBe(EMPTY_VALUE);
  });

  it('formats in the given locale', () => {
    const attribute = findAttribute(mockAttributeSchema, 'Budget share')!;
    expect(formatAttributeValue(workPackage, attribute, { ...options, locale: 'de' })).toBe('0,25');
  });

  describe('of a linked collection', () => {
    const elements = mockSpentUnits._embedded.elements;

    it('shows the spent units per cost type', () => {
      expect(formatAttributeValue(workPackage, spentUnits, options, elements)).toBe('1 Work phone, 2.5 Car kilometers');
    });

    it('formats the units in the given locale', () => {
      expect(formatAttributeValue(workPackage, spentUnits, { ...options, locale: 'de' }, elements))
        .toBe('1 Work phone, 2,5 Car kilometers');
    });

    it('keeps every digit of the units, without the noise of summing floats', () => {
      const units = (spentUnits:number) => [{ spentUnits, _links: { costType: { href: '/api/v3/cost_types/2', title: 'Car kilometers' } } }];

      expect(formatAttributeValue(workPackage, spentUnits, options, units(0.0004))).toBe('0.0004 Car kilometers');
      expect(formatAttributeValue(workPackage, spentUnits, options, units(1.23456))).toBe('1.23456 Car kilometers');
      expect(formatAttributeValue(workPackage, spentUnits, { ...options, locale: 'de' }, units(1234.5678)))
        .toBe('1.234,5678 Car kilometers');
      expect(formatAttributeValue(workPackage, spentUnits, options, units(0.1 + 0.2))).toBe('0.3 Car kilometers');
    });

    it('shows elements of another kind by their title', () => {
      const titled = [{ _links: { self: { href: '/api/v3/things/1', title: 'Thing' } } }, { name: 'Other' }];

      expect(formatAttributeValue(workPackage, spentUnits, options, titled)).toBe('Thing, Other');
    });

    it('shows an empty or not yet loaded collection as empty', () => {
      expect(formatAttributeValue(workPackage, spentUnits, options, [])).toBe(EMPTY_VALUE);
      expect(formatAttributeValue(workPackage, spentUnits, options)).toBe(EMPTY_VALUE);
    });
  });
});

describe('linkedCollectionHref', () => {
  it('tells where a collection the work package only links to is found', () => {
    expect(linkedCollectionHref(workPackage, spentUnits)).toBe(SPENT_UNITS_HREF);
  });

  it('gives nothing for other attributes or a collection the user may not see', () => {
    const unlinked = { ...workPackage, _links: { ...workPackage._links, costsByType: undefined } } as WorkPackage;

    expect(linkedCollectionHref(workPackage, findAttribute(mockAttributeSchema, 'status')!)).toBeUndefined();
    expect(linkedCollectionHref(unlinked, spentUnits)).toBeUndefined();
  });
});

describe('usesDateTimeSettings', () => {
  const uses = (reference:string) => usesDateTimeSettings(findAttribute(mockAttributeSchema, reference)!);

  it('holds for dates and date times only', () => {
    expect(uses('startDate')).toBe(true);
    expect(uses('createdAt')).toBe(true);
    expect(uses('status')).toBe(false);
    expect(uses('estimatedTime')).toBe(false);
  });
});

describe('isPrincipal', () => {
  const principal = (reference:string) => isPrincipal(findAttribute(mockAttributeSchema, reference)!);

  it('takes every attribute holding users for people, custom fields too', () => {
    expect(principal('assignee')).toBe(true);
    expect(principal('Content owner')).toBe(true);
  });

  it('leaves everything else plain', () => {
    expect(principal('targetVersions')).toBe(false);
    expect(principal('Department')).toBe(false);
  });
});

describe('principalsOf', () => {
  const principals = (reference:string) => principalsOf(workPackage, findAttribute(mockAttributeSchema, reference)!);

  it('lists everyone an attribute holds, with where to find them', () => {
    expect(principals('Content owner')).toEqual([
      { name: 'Jean Cérien', href: '/api/v3/users/4' },
      { name: 'Hugo Martins', href: '/api/v3/users/5' },
    ]);
  });

  it('lists nobody for an empty attribute', () => {
    expect(principals('responsible')).toEqual([]);
  });
});
