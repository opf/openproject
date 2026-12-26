import type { BlockNoteEditor } from '@blocknote/core';
import { CodeSquareIcon, LinkIcon, PlusIcon, ProjectIcon } from '@primer/octicons-react';
import i18n from '../services/i18n.ts';
import { getAliases } from '../services/slashMenuAliases';
import { insertPendingInlineWorkPackage } from './WorkPackage/Inline/pending';
import { insertPendingAttribute } from './Attribute/Shared/pending';
import { projectAttributes } from './Attribute/Project/source';
import { workPackageAttributes } from './Attribute/WorkPackage/source';
import { pendingBlockRegistry } from './WorkPackage/Block/pendingBlockRegistry';
import { canBlockWorkPackageReplaceCurrentBlock } from '../utils/blockContent.ts';
import { canCreateWorkPackages } from '../services/openProjectApi/workPackageCreation.ts';
import { uniqueId } from '../utils/id';
import type { AnyEditor } from '../editorTypes';
import type { PendingMode } from './WorkPackage/Shared/types';

function insertBlockWorkPackage(editor:AnyEditor, mode:PendingMode):void {
  const blockId = editor.getTextCursorPosition()?.block?.id as string | undefined;
  if (!blockId) return;

  // The block's component mounts during insertBlocks and reads its pending
  // mode right away, so the mode has to be registered under a known id first.
  const pendingBlockId = uniqueId();
  pendingBlockRegistry.add(pendingBlockId, mode);

  const block = {
    id: pendingBlockId,
    type: 'openProjectWorkPackageBlock' as const,
    props: {},
  } as Parameters<typeof editor.insertBlocks>[0][number];

  const [insertedBlock] = editor.insertBlocks([block], blockId, 'after');
  if (!insertedBlock?.id) {
    pendingBlockRegistry.delete(pendingBlockId);
    return;
  }

  // In a shadow root a focused editor moves this selection to a neighboring card.
  editor.blur();
  editor.removeBlocks([blockId]);
}

function insertPendingWorkPackage(editor:AnyEditor, mode:PendingMode):void {
  if (canBlockWorkPackageReplaceCurrentBlock(editor)) {
    insertBlockWorkPackage(editor, mode);
  } else {
    insertPendingInlineWorkPackage(editor, mode);
  }
}

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const workPackageSlashMenu = (editor:BlockNoteEditor<any>) => ({
  title: i18n.t('slashMenu.title'),
  onItemClick: () => insertPendingWorkPackage(editor, 'link'),
  aliases: [...getAliases('link')],
  group: 'OpenProject',
  icon: <LinkIcon size={18} />,
  subtext: i18n.t('slashMenu.subtext'),
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const createWorkPackageSlashMenu = (editor:BlockNoteEditor<any>) => ({
  title: i18n.t('slashMenu.create.title'),
  onItemClick: () => insertPendingWorkPackage(editor, 'create'),
  aliases: [...getAliases('create')],
  group: 'OpenProject',
  icon: <PlusIcon size={18} />,
  subtext: i18n.t('slashMenu.create.subtext'),
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const workPackageAttributeSlashMenu = (editor:BlockNoteEditor<any>) => ({
  title: i18n.t('slashMenu.attribute.title'),
  onItemClick: () => insertPendingAttribute(editor, workPackageAttributes),
  aliases: [...getAliases('attribute')],
  group: 'OpenProject',
  icon: <CodeSquareIcon size={18} />,
  subtext: i18n.t('slashMenu.attribute.subtext'),
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const projectAttributeSlashMenu = (editor:BlockNoteEditor<any>) => ({
  title: i18n.t('slashMenu.projectAttribute.title'),
  onItemClick: () => insertPendingAttribute(editor, projectAttributes),
  aliases: [...getAliases('projectAttribute')],
  group: 'OpenProject',
  icon: <ProjectIcon size={18} />,
  subtext: i18n.t('slashMenu.projectAttribute.subtext'),
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const supportsProjectAttributes = (editor:BlockNoteEditor<any>) =>
  projectAttributes.inlineType in editor.schema.inlineContentSchema;

// eslint-disable-next-line @typescript-eslint/no-explicit-any
export const getOpenProjectSlashMenuItems = (editor:BlockNoteEditor<any>) => [
  workPackageSlashMenu(editor),
  ...(canCreateWorkPackages() ? [createWorkPackageSlashMenu(editor)] : []),
  workPackageAttributeSlashMenu(editor),
  ...(supportsProjectAttributes(editor) ? [projectAttributeSlashMenu(editor)] : []),
];
