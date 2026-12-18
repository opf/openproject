import { beforeEach, describe, expect, it } from 'vitest';
import { initOpenProjectApi } from '../../../lib/services/openProjectApi/client';
import { findWorkPackageReferences } from '../../../lib/utils/workPackageReferences';

function referencedIds(text:string) {
  return findWorkPackageReferences(text).map(({ wp }) => wp);
}

describe('findWorkPackageReferences', () => {
  beforeEach(() => initOpenProjectApi({ baseUrl: 'http://localhost:3000' }));

  it.each([
    ['#', { inline: 'xxs' }],
    ['##', { inline: 'xs' }],
    ['###', { inline: 's' }],
    ['####', { block: 'm' }],
  ])('sizes a %s reference like the hash menu does', (hashes, sizes) => {
    expect(findWorkPackageReferences(`${hashes}123`)).toEqual([{ wp: '123', sizes, start: 0, end: hashes.length + 3 }]);
  });

  it('ignores five or more hashes', () => {
    expect(findWorkPackageReferences('#####123')).toEqual([]);
  });

  it('finds semantic identifiers', () => {
    expect(referencedIds('See #PROJ-42 and ##TEST-123')).toEqual(['PROJ-42', 'TEST-123']);
  });

  it.each(['(#1)', '[#1]', 'a, #1', '~#1', '-#1', '>#1', '#1.', '#1, next', '#1<', '#1! next'])(
    'finds a reference bounded like OpenProject does in %s',
    (text) => {
      expect(referencedIds(text)).toEqual(['1']);
    }
  );

  it.each(['a#1', '!#1', '#1a', '#1.5', '#1-2', '#0', '#', 'C#', '#utf-8', '#Proj-1'])('finds no reference in %s', (text) => {
    expect(findWorkPackageReferences(text)).toEqual([]);
  });

  it('finds URLs of this instance without their trailing punctuation', () => {
    const text = 'See http://localhost:3000/wp/123.';
    expect(findWorkPackageReferences(text)).toEqual([{
      wp: '123',
      sizes: { inline: 's', block: 'm' },
      start: 4,
      end: text.length - 1,
      href: 'http://localhost:3000/wp/123',
    }]);
  });

  it('ignores foreign URLs and the hashes inside URLs', () => {
    expect(findWorkPackageReferences('https://example.com/wp/123 https://example.com/#456')).toEqual([]);
  });

  it('finds URLs and hash references in reading order', () => {
    expect(referencedIds('#1 http://localhost:3000/wp/2 ##3')).toEqual(['1', '2', '3']);
  });
});
