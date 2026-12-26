import { describe, expect, it } from 'vitest';
import { isNested, listedValues, toAllowedValues } from '../../../../lib/components/Shared/options';

describe('toAllowedValues', () => {
  it('carries the ancestors a nested resource names, and whether it is favored', () => {
    expect(toAllowedValues([
      {
        name: 'Subproject',
        identifier: 'subproject',
        favorited: true,
        _links: {
          self: { href: '/api/v3/projects/3' },
          ancestors: [
            { href: '/api/v3/projects/1', title: 'Root' },
            { href: '/api/v3/projects/2', title: 'Parent' },
          ],
        },
      },
      { name: 'Flat', _links: { self: { href: '/api/v3/projects/9' } } },
    ])).toEqual([
      {
        href: '/api/v3/projects/3',
        label: 'Subproject',
        identifier: 'subproject',
        favored: true,
        ancestors: ['/api/v3/projects/1', '/api/v3/projects/2'],
      },
      // Nothing but projects is favored, and silence is not a claim to be one.
      { href: '/api/v3/projects/9', label: 'Flat' },
    ]);
  });

  // A hierarchy item names itself in its self link alone and hangs on a parent
  // rather than on ancestors; its root names nothing and is no value to pick.
  it('names a hierarchy item by its self link and drops the nameless root', () => {
    expect(toAllowedValues([
      { id: 1, _links: { self: { href: '/api/v3/custom_field_items/1' } } },
      {
        id: 2,
        _links: {
          self: { href: '/api/v3/custom_field_items/2', title: 'room 1 (R1)' },
          parent: { href: '/api/v3/custom_field_items/1' },
        },
      },
      {
        id: 3,
        _links: {
          self: { href: '/api/v3/custom_field_items/3', title: 'room 1a' },
          parent: { href: '/api/v3/custom_field_items/2', title: 'room 1 (R1)' },
        },
      },
    ])).toEqual([
      { href: '/api/v3/custom_field_items/2', label: 'room 1 (R1)', ancestors: ['/api/v3/custom_field_items/1'] },
      { href: '/api/v3/custom_field_items/3', label: 'room 1a', ancestors: ['/api/v3/custom_field_items/2'] },
    ]);
  });
});

describe('isNested', () => {
  it('goes by the ancestors of the values, not by the nesting on show', () => {
    expect(isNested([{ href: '/items/2', label: 'room 1 (R1)', ancestors: ['/items/1'] }])).toBe(true);
    expect(isNested([{ href: '/users/5', label: 'Elif Yildiz' }])).toBe(false);
    expect(isNested([])).toBe(false);
  });
});

describe('listedValues', () => {
  const root = { href: '/api/v3/projects/1', label: 'Root' };
  const child = {
    href: '/api/v3/projects/2',
    label: 'Child',
    favored: true,
    ancestors: ['/api/v3/projects/1'],
  };
  const grandchild = {
    href: '/api/v3/projects/3',
    label: 'Grandchild',
    ancestors: ['/api/v3/projects/1', '/api/v3/projects/2'],
  };
  const sibling = {
    href: '/api/v3/projects/4',
    label: 'Sibling',
    ancestors: ['/api/v3/projects/1'],
  };
  const all = new Set([root.href, child.href, grandchild.href, sibling.href]);

  it('lists only the roots while nothing is unfolded', () => {
    const listed = listedValues([root, child, grandchild], new Set());

    expect(listed.map((value) => value.label)).toEqual(['Root']);
    expect(listed[0]).toMatchObject({ depth: 0, hasChildren: true, expanded: false });
  });

  it('walks each unfolded parent into its children, one level in at a time', () => {
    expect(listedValues([root, child, grandchild], all).map((value) => [value.label, value.depth]))
      .toEqual([['Root', 0], ['Child', 1], ['Grandchild', 2]]);
  });

  it('stops where the unfolding does', () => {
    expect(listedValues([root, child, grandchild], new Set([root.href])).map((value) => value.label))
      .toEqual(['Root', 'Child']);
  });

  it('keeps the children of a parent together and in the order given', () => {
    expect(listedValues([root, child, sibling, grandchild], all).map((value) => value.label))
      .toEqual(['Root', 'Child', 'Grandchild', 'Sibling']);
  });

  it('roots a value whose ancestors are not listed', () => {
    expect(listedValues([grandchild], all)).toMatchObject([{ depth: 0, hasChildren: false }]);
    expect(listedValues([child, grandchild], all).map((value) => [value.label, value.depth]))
      .toEqual([['Child', 0], ['Grandchild', 1]]);
  });

  it('marks a favorite wherever it stands in the tree', () => {
    expect(listedValues([root, child], all).map((value) => [value.label, value.favored]))
      .toEqual([['Root', undefined], ['Child', true]]);
  });

  it('unfolds nothing for a parent whose children are not listed', () => {
    expect(listedValues([root], all)).toMatchObject([{ hasChildren: false, expanded: false }]);
  });
});
