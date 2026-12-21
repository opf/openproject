import { useState } from 'react';
import type { BlockNoteEditor } from '@blocknote/core';
import { useSelectedBlocks } from '@blocknote/react';
import { selectBlockNode } from '../../../utils/selection';
import { useCloseOptionsOnDeselect } from '../../../hooks/useCloseOptionsOnDeselect';
import { blockDragProps } from '../../../utils/blockDrag';
import type { AttributeDisplay } from '../Shared/display';
import { useWorkPackageAttribute } from '../WorkPackage/useWorkPackageAttribute';
import { useAttributeOptions } from '../Shared/useAttributeOptions';
import { AttributeOptionsPopover } from '../Shared/AttributeOptionsPopover';
import { BlockAttributeFrame, MenuAnchor } from '../Shared/atoms';
import { attributeTitle, BlockAttributeView } from '../Shared/AttributeView';
import type { AttributeProps } from '../Shared/types';

interface BlockAttributeProps {
  blockId:string;
  content:AttributeProps;
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  editor:BlockNoteEditor<any, any, any>;
  onDisplayChange:(display:AttributeDisplay) => void;
}

export function BlockAttribute({ blockId, content, editor, onDisplayChange }:BlockAttributeProps) {
  const { wpid, displayId, attribute, display } = content;
  const resolved = useWorkPackageAttribute(wpid, attribute, display);
  const { setElementRef, options, active, pick, toggleProps } = useAttributeOptions({
    editor,
    content,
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
      title={attributeTitle(resolved, displayId)}
      $selected={selected || options.isOpen}
      {...blockDragProps(editor, blockId)}
      {...toggleProps}
    >
      <MenuAnchor ref={setMenuAnchor} />
      <BlockAttributeView resolved={resolved} display={display} reference={attribute} />
      {options.isOpen && (
        <AttributeOptionsPopover
          resolved={resolved}
          displayId={displayId}
          reference={attribute}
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
