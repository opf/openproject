import { useState } from 'react';
import type { BlockNoteEditor } from '@blocknote/core';
import { useSelectedBlocks } from '@blocknote/react';
import { selectBlockNode } from '../../../utils/selection';
import { useCloseOptionsOnDeselect } from '../../../hooks/useCloseOptionsOnDeselect';
import { blockDragProps } from '../../../utils/blockDrag';
import type { AttributeDisplay } from '../Shared/display';
import { useAttribute } from '../Shared/useAttribute';
import { useAttributeOptions } from '../Shared/useAttributeOptions';
import { AttributeOptionsPopover } from '../Shared/AttributeOptionsPopover';
import { BlockAttributeFrame, MenuAnchor } from '../Shared/atoms';
import { BlockAttributeView } from '../Shared/AttributeView';
import { attributeTitle } from '../Shared/identity';
import type { AttributeSource } from '../Shared/source';
import type { AttributeReference, AttributeResource } from '../Shared/types';

interface BlockAttributeProps<Resource extends AttributeResource> {
  source:AttributeSource<Resource>;
  blockId:string;
  reference:AttributeReference;
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  editor:BlockNoteEditor<any, any, any>;
  onDisplayChange:(display:AttributeDisplay) => void;
}

export function BlockAttribute<Resource extends AttributeResource>({
  source,
  blockId,
  reference,
  editor,
  onDisplayChange,
}:BlockAttributeProps<Resource>) {
  const resolved = useAttribute(source, reference);
  const { setElementRef, options, active, pick, toggleProps } = useAttributeOptions({
    editor,
    source,
    reference,
    resolved,
    onDisplayChange,
    onActivate: () => selectBlockNode(editor, blockId),
  });
  const selected = useSelectedBlocks(editor).some((block) => block.id === blockId);
  useCloseOptionsOnDeselect(selected, options);
  const [menuAnchor, setMenuAnchor] = useState<HTMLSpanElement | null>(null);

  return (
    <BlockAttributeFrame
      ref={setElementRef}
      title={attributeTitle(source, resolved, reference)}
      $selected={selected || options.isOpen}
      {...blockDragProps(editor, blockId)}
      {...toggleProps}
    >
      <MenuAnchor ref={setMenuAnchor} />
      <BlockAttributeView source={source} resolved={resolved} display={reference.display} reference={reference.attribute} />
      {options.isOpen && (
        <AttributeOptionsPopover
          source={source}
          resolved={resolved}
          reference={reference}
          active={active}
          anchorEl={menuAnchor}
          autoFocus={options.takesFocus}
          onClose={options.close}
          onRestoreFocus={() => editor.focus()}
          onPick={pick}
          onRemove={() => editor.removeBlocks([blockId])}
        />
      )}
    </BlockAttributeFrame>
  );
}
