import { describe, expect, it } from 'vitest';
import { externalTextOf } from '../../../../../lib/components/Attribute/Project/source';

const description = { projectId: '11', identifier: 'apollo', attribute: 'description', display: 'value' };

describe('externalTextOf', () => {
  it('names the project and the attribute', () => {
    expect(externalTextOf(description)).toBe('apollo: description');
  });

  it('falls back to the numeric ID', () => {
    expect(externalTextOf({ ...description, identifier: '' })).toBe('11: description');
  });

  it.each([{ projectId: '' }, { projectId: 'pending:1' }, { attribute: '' }])('has no text for %o', (missing) => {
    expect(externalTextOf({ ...description, ...missing })).toBeNull();
  });
});
