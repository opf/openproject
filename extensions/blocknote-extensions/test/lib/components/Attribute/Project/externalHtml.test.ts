// @vitest-environment jsdom
import { describe, expect, it } from 'vitest';
import { buildAttributeExternalDOM } from '../../../../../lib/components/Attribute/Shared/externalHtml';
import {
  computeProjectAttributeExternalData,
  parseProjectAttributeExternalHTML,
} from '../../../../../lib/components/Attribute/Project/externalHtml';

const status = { projectId: '11', identifier: 'apollo', attribute: 'status', display: 'value' };

const text = (props:Parameters<typeof computeProjectAttributeExternalData>[0]) =>
  computeProjectAttributeExternalData(props)?.text;

describe('external HTML of a project attribute', () => {
  it.each([
    ['label', 'projectLabel:apollo:"status"'],
    ['value', 'projectValue:apollo:"status"'],
    ['both', 'projectLabel:apollo:"status": projectValue:apollo:"status"'],
  ])('holds the %s as attribute macros', (display, macros) => {
    expect(text({ ...status, display })).toBe(macros);
  });

  it('falls back to the numeric id', () => {
    expect(text({ ...status, identifier: '' })).toBe('projectValue:11:"status"');
  });

  it.each([{ projectId: '' }, { projectId: 'pending:1' }, { attribute: '' }])('is empty for %o', (missing) => {
    expect(computeProjectAttributeExternalData({ ...status, ...missing })).toBeNull();
  });

  it.each(['inline', 'block'] as const)('parses back the %s props it was built from', (kind) => {
    const element = buildAttributeExternalDOM(computeProjectAttributeExternalData(status, kind)!, document);

    expect(parseProjectAttributeExternalHTML(element, kind)).toEqual(status);
    expect(parseProjectAttributeExternalHTML(element, kind === 'block' ? 'inline' : 'block')).toBeUndefined();
  });
});
