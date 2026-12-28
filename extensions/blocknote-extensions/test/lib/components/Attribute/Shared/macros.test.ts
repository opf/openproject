import { describe, expect, it } from 'vitest';
import { findAttributeMacros } from '../../../../../lib/components/Attribute/Shared/macros';

describe('findAttributeMacros', () => {
  it('finds a value macro with an id', () => {
    expect(findAttributeMacros('workPackageValue:58:assignee')).toEqual([
      { model: 'workPackage', reference: '58', attribute: 'assignee', display: 'value', start: 0, end: 28 },
    ]);
  });

  it('finds a label macro with a semantic identifier', () => {
    expect(findAttributeMacros('workPackageLabel:PROJ-58:assignee')).toEqual([
      { model: 'workPackage', reference: 'PROJ-58', attribute: 'assignee', display: 'label', start: 0, end: 33 },
    ]);
  });

  it('finds a macro of a project', () => {
    expect(findAttributeMacros('projectValue:apollo:status')).toEqual([
      { model: 'project', reference: 'apollo', attribute: 'status', display: 'value', start: 0, end: 26 },
    ]);
  });

  it('unquotes a subject and a custom field name', () => {
    expect(findAttributeMacros('workPackageValue:"my subject":"Content owner"')).toEqual([
      { model: 'workPackage', reference: 'my subject', attribute: 'Content owner', display: 'value', start: 0, end: 45 },
    ]);
  });

  it('locates macros within text', () => {
    expect(findAttributeMacros('Owner workPackageValue:58:assignee and due workPackageValue:58:dueDate.')).toEqual([
      { model: 'workPackage', reference: '58', attribute: 'assignee', display: 'value', start: 6, end: 34 },
      { model: 'workPackage', reference: '58', attribute: 'dueDate', display: 'value', start: 43, end: 70 },
    ]);
  });

  it('merges the label and value of one attribute into both', () => {
    expect(findAttributeMacros('workPackageLabel:58:"assignee": workPackageValue:58:"assignee"')).toEqual([
      { model: 'workPackage', reference: '58', attribute: 'assignee', display: 'both', start: 0, end: 62 },
    ]);
  });

  it('keeps the label and value of different attributes apart', () => {
    expect(findAttributeMacros('workPackageLabel:58:assignee: workPackageValue:58:status')).toEqual([
      { model: 'workPackage', reference: '58', attribute: 'assignee', display: 'label', start: 0, end: 28 },
      { model: 'workPackage', reference: '58', attribute: 'status', display: 'value', start: 30, end: 56 },
    ]);
  });

  it('merges the label and value written without a space between them', () => {
    expect(findAttributeMacros('projectLabel:apollo:status:projectValue:apollo:status')).toEqual([
      { model: 'project', reference: 'apollo', attribute: 'status', display: 'both', start: 0, end: 53 },
    ]);
  });

  it('keeps the label and value of a work package and a project apart', () => {
    expect(findAttributeMacros('workPackageLabel:58:status: projectValue:58:status').map(({ model, display }) => [model, display]))
      .toEqual([['workPackage', 'label'], ['project', 'value']]);
  });

  it('includes the layout argument', () => {
    expect(findAttributeMacros('workPackageValue:58:targetVersions:singleline')).toEqual([
      { model: 'workPackage', reference: '58', attribute: 'targetVersions', display: 'value', start: 0, end: 45 },
    ]);
  });

  it.each([
    'workPackageValue:assignee',
    'workPackageValue:targetVersions:singleline',
    'projectValue:status',
    'versionValue:12:status',
    'myworkPackageValue:58:assignee',
  ])('ignores %s', (text) => {
    expect(findAttributeMacros(text)).toEqual([]);
  });
});
