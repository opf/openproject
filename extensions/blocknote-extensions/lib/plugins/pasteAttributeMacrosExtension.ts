import { createExtension } from '@blocknote/core';
import type { AnyEditor } from '../editorTypes';
import { pasteAttributeMacrosPlugin } from './pasteAttributeMacrosPlugin';

// Bundled into the block specs of the attributes, like PasteWorkPackageLinkExtension.
export const PasteAttributeMacrosExtension = createExtension(({ editor }:{ editor:AnyEditor }) => ({
  key: 'pasteAttributeMacros',
  prosemirrorPlugins: [pasteAttributeMacrosPlugin(editor)],
}))();
