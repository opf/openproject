// @vitest-environment jsdom

import { describe, it, expect, beforeEach, afterAll, vi } from 'vitest';
import { BlockNoteEditor } from '@blocknote/core';
import { filterSuggestionItems } from '@blocknote/core/extensions';
import { CodeSquareIcon } from '@primer/octicons-react';
import { getOpenProjectSlashMenuItems } from '../../../lib/components/SlashMenu';
import { probeCreateWorkPackagePermission } from '../../../lib/services/openProjectApi/workPackageCreation';
import i18n from '../../../lib/services/i18n';
import { createHeadlessEditor } from '../../helpers/headlessEditor';

const editor = createHeadlessEditor('') as any;

const setLang = async (lang:string) => i18n.changeLanguage(lang);

function answerPermissionProbeWith(status:number):Promise<boolean> {
  vi.stubGlobal('fetch', () => Promise.resolve({
    ok: status < 400,
    status,
    statusText: 'stubbed',
    json: () => Promise.resolve({}),
  }));
  return probeCreateWorkPackagePermission();
}

describe('getOpenProjectSlashMenuItems', () => {
  const linkItem = () => getOpenProjectSlashMenuItems(editor)[0];
  const createItem = () => getOpenProjectSlashMenuItems(editor)[1];

  beforeEach(() => answerPermissionProbeWith(200));

  afterAll(() => vi.unstubAllGlobals());

  it('is translated to German', async () => {
    await setLang('de');
    const slashMenu = linkItem();
    expect(slashMenu.title).toBe('Vorhandenes Arbeitspaket verlinken');
  });

  it('is translated to English', async () => {
    await setLang('en');
    const slashMenu = linkItem();
    expect(slashMenu.title).toBe('Link existing work package');
  });

  it('calculates all possible aliases for the slash menu', async () => {
    await setLang('en');
    const slashMenu = linkItem();
    const actual = slashMenu.aliases;
    const expected = [
      'openproject work package link', 'openproject workpackage link', 'openproject wp link',
      'op work package link', 'op workpackage link', 'op wp link',
      'openproject link work package', 'openproject link workpackage', 'openproject link wp',
      'op link work package', 'op link workpackage', 'op link wp',
      'work package openproject link', 'work package op link',
      'workpackage openproject link', 'workpackage op link',
      'wp openproject link', 'wp op link',
      'work package link openproject', 'work package link op',
      'workpackage link openproject', 'workpackage link op',
      'wp link openproject', 'wp link op',
      'link work package openproject', 'link work package op',
      'link workpackage openproject', 'link workpackage op',
      'link wp openproject', 'link wp op',
      'link openproject work package', 'link openproject workpackage', 'link openproject wp',
      'link op work package', 'link op workpackage', 'link op wp',
    ];
    expect(actual.sort()).toEqual(expected.sort());
  });

  it('keeps English aliases even when language is German', async () => {
    await setLang('de');
    const slashMenu = linkItem();
    const actual = slashMenu.aliases;

    expect(actual).toContain('openproject work package link');
    expect(actual).toContain('openproject Arbeitspaket link');
    expect(actual).toContain('openproject wp link');
    expect(actual).toContain('openproject ap link');

    await setLang('en');
  });

  const itemTitled = (title:string) => getOpenProjectSlashMenuItems(editor).find((item) => item.title === title)!;

  const titles = () => getOpenProjectSlashMenuItems(editor).map((item) => item.title);

  it('offers the create item next to the link item', async () => {
    await setLang('en');

    expect(titles()).toEqual(['Link existing work package', 'Create new work package', 'Work package attribute', 'Project attribute']);
    expect(createItem().aliases).toContain('openproject work package create');
  });

  it('drops the create item for a user who may not create work packages', async () => {
    await setLang('en');
    await answerPermissionProbeWith(403);

    expect(titles()).toEqual(['Link existing work package', 'Work package attribute', 'Project attribute']);
  });

  it('finds the attribute item by its aliases', async () => {
    await setLang('en');
    const attributeItem = itemTitled('Work package attribute');

    expect(attributeItem.aliases).toContain('openproject work package attribute');
    expect(attributeItem.aliases).toContain('wp attribute op');
  });

  it('shows the attribute item with the code-square icon', () => {
    const attributeItem = itemTitled('Work package attribute');
    expect(attributeItem.icon.type).toBe(CodeSquareIcon);
  });

  it('finds the project attribute item by its aliases', async () => {
    await setLang('en');
    const { aliases } = itemTitled('Project attribute');

    expect(aliases).toContain('openproject project attribute');
    expect(aliases).toContain('attribute project op');
    expect(aliases.filter((alias) => alias.includes('work package'))).toEqual([]);
  });

  it.each(['en', 'de'])('offers the project attribute alone to a search for it in "%s"', async (lang) => {
    await setLang(lang);
    const [title] = titles().slice(-1);
    const found = (query:string) => filterSuggestionItems(getOpenProjectSlashMenuItems(editor), query).map((item) => item.title);

    expect(found('project attribute')).toEqual([title]);
    expect(found(title)).toEqual([title]);
    expect(found('attribute')).toHaveLength(2);

    await setLang('en');
  });

  it('offers no project attribute in an editor that cannot hold one', async () => {
    await setLang('en');
    const items = getOpenProjectSlashMenuItems(BlockNoteEditor.create() as any);

    expect(items.map((item) => item.title)).not.toContain('Project attribute');
  });
});
