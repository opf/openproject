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

import { filterSuggestionItems } from '@blocknote/core/extensions';
import { BlockNoteView } from '@blocknote/mantine';
import {
  BasicTextStyleButton,
  BlockTypeSelect,
  CreateLinkButton,
  FormattingToolbar,
  FormattingToolbarController,
  getDefaultReactSlashMenuItems,
  SuggestionMenuController,
  useCreateBlockNote,
} from '@blocknote/react';
import {
  getOpenProjectSlashMenuItems,
  initializeOpBlockNoteExtensions,
  OpenProjectHashMenu,
  ShadowDomWrapper,
  useCreateWorkPackageFromSelection,
} from '@openproject/blocknote-extensions';
import { useEffect, useMemo } from 'react';
import { useBlockNoteLocale } from '../hooks/useBlockNoteLocale';
import { useOpTheme } from '../hooks/useOpTheme';
import { MessageEditor, messageSchema } from './messageSchema';

export interface Person {
  id:number;
  name:string;
}

export interface PlannerMessageEditorProps {
  label:string;
  placeholder?:string;
  openProjectUrl:string;
  projectId?:string;
  styleTarget:HTMLElement;
  /** Where nothing cuts the menus off. */
  menuTarget:HTMLElement;
  mentions:boolean;
  findPeople:(query:string) => Promise<Person[]>;
  uploadFile:(file:File) => Promise<Record<string, unknown>>;
  onReady:(editor:MessageEditor) => void;
  onChange:() => void;
}

export function PlannerMessageEditor({
  label,
  placeholder = label,
  openProjectUrl,
  projectId,
  styleTarget,
  menuTarget,
  mentions,
  findPeople,
  uploadFile,
  onReady,
  onChange,
}:PlannerMessageEditorProps) {
  const { localeString, localeDictionary } = useBlockNoteLocale(window.I18n.locale);
  useMemo(() => {
    initializeOpBlockNoteExtensions({ baseUrl: openProjectUrl, locale: localeString, projectId });
  }, [openProjectUrl, localeString, projectId]);

  const editor = useCreateBlockNote({
    schema: messageSchema,
    dictionary: {
      ...localeDictionary,
      placeholders: { ...localeDictionary.placeholders, default: '', emptyDocument: placeholder },
    },
    domAttributes: { editor: { 'aria-label': label } },
    uploadFile,
    trailingBlock: false,
  }, []);
  const theme = useOpTheme();

  useEffect(() => onReady(editor), [editor, onReady]);

  const { createWorkPackageButton, createWorkPackageModal } = useCreateWorkPackageFromSelection(
    editor,
  );

  const getSlashItems = (query:string) => Promise.resolve(filterSuggestionItems(
    [...getOpenProjectSlashMenuItems(editor as unknown as Parameters<typeof getOpenProjectSlashMenuItems>[0]), ...getDefaultReactSlashMenuItems(editor)],
    query,
  ));

  const getPeople = async (query:string) => (await findPeople(query)).map(({ id, name }) => ({
    title: name,
    onItemClick: () => editor.insertInlineContent(
      [{ type: 'mention', props: { userId: String(id), name } }, ' '],
      { updateSelection: true },
    ),
  }));

  return (
    <ShadowDomWrapper target={styleTarget}>
      <BlockNoteView
        editor={editor}
        theme={theme}
        className="planner-message-editor"
        slashMenu={false}
        sideMenu={false}
        formattingToolbar={false}
        portalElements={{ default: menuTarget }}
        onChange={onChange}
      >
        <FormattingToolbarController
          formattingToolbar={() => (
            <FormattingToolbar>
              <BlockTypeSelect />
              <BasicTextStyleButton basicTextStyle="bold" />
              <BasicTextStyleButton basicTextStyle="italic" />
              <BasicTextStyleButton basicTextStyle="strike" />
              <BasicTextStyleButton basicTextStyle="code" />
              <CreateLinkButton />
              {createWorkPackageButton}
            </FormattingToolbar>
          )}
        />
        {createWorkPackageModal}
        <SuggestionMenuController triggerCharacter="/" getItems={getSlashItems} />
        {mentions && <SuggestionMenuController triggerCharacter="@" getItems={getPeople} />}
        <OpenProjectHashMenu />
      </BlockNoteView>
    </ShadowDomWrapper>
  );
}
