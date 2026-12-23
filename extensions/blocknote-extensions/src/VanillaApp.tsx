import { useCallback } from 'react';
import { BlockNoteSchema, combineByGroup } from '@blocknote/core';
import { filterSuggestionItems } from '@blocknote/core/extensions';
import '@blocknote/core/fonts/inter.css';
import {
  createReactDiagramBlockSpec,
  getDiagramBlockTypeSelectItems,
  getDiagramSlashMenuItems,
} from '@blocknote/diagram-block';
import { BlockNoteView } from '@blocknote/mantine';
import '@blocknote/mantine/style.css';
import {
  createReactInlineMathSpec,
  createReactMathBlockSpec,
  getMathBlockTypeSelectItems,
  getMathSlashMenuItems,
} from '@blocknote/math-block';
import '@blocknote/math-block/style.css';
import {
  blockTypeSelectItems,
  FormattingToolbar,
  FormattingToolbarController,
  getDefaultReactSlashMenuItems,
  getFormattingToolbarItems,
  SuggestionMenuController,
  useBlockNoteEditor,
  useCreateBlockNote,
} from '@blocknote/react';

// Same block names as in OpenProject's editor, so content can be compared between both.
const schema = BlockNoteSchema.create().extend({
  blockSpecs: {
    mathBlock: createReactMathBlockSpec(),
    diagram: createReactDiagramBlockSpec(),
  },
  inlineContentSpecs: {
    math: createReactInlineMathSpec(),
  },
});

type EditorType = typeof schema.BlockNoteEditor;

function buildSlashMenuItems(editor:EditorType) {
  return combineByGroup(
    getDefaultReactSlashMenuItems(editor),
    getMathSlashMenuItems(editor),
    getDiagramSlashMenuItems(editor),
  );
}

function VanillaFormattingToolbar() {
  const editor = useBlockNoteEditor(schema);

  return (
    <FormattingToolbarController
      formattingToolbar={() => (
        <FormattingToolbar>
          {getFormattingToolbarItems([
            ...blockTypeSelectItems(editor),
            ...getMathBlockTypeSelectItems(editor),
            ...getDiagramBlockTypeSelectItems(editor),
          ])}
        </FormattingToolbar>
      )}
    />
  );
}

export default function VanillaApp() {
  const editor = useCreateBlockNote({ schema });

  const getSlashItems = useCallback(
    // eslint-disable-next-line @typescript-eslint/require-await
    async (query:string) => filterSuggestionItems(buildSlashMenuItems(editor), query),
    [editor]
  );

  return (
    <BlockNoteView editor={editor} slashMenu={false} formattingToolbar={false}>
      <VanillaFormattingToolbar />

      <SuggestionMenuController
        triggerCharacter="/"
        getItems={getSlashItems}
      />
    </BlockNoteView>
  );
}
