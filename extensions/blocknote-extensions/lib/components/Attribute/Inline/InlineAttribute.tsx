import { useState } from 'react';
import type { BlockNoteEditor } from '@blocknote/core';
import { isPendingWpid } from '../../../utils/pending';
import { findInlineNodeAtDOM, removeInlineNodeAt, selectInlineNodeAtDOM } from '../../../utils/inlineActions';
import { useColors } from '../../../services/colors';
import { useIsNodeInSelection } from '../../../hooks/useIsNodeInSelection';
import { useCloseOptionsOnDeselect } from '../../../hooks/useCloseOptionsOnDeselect';
import type { AttributeDisplay } from '../Shared/display';
import { useAttribute } from '../Shared/useAttribute';
import { pendingAttributes } from '../Shared/pending';
import { InsertAttributeModal } from '../Shared/InsertAttributeModal';
import { AttributeOptionsPopover } from '../Shared/AttributeOptionsPopover';
import { InlineAttributeFrame } from '../Shared/atoms';
import { AttributeView } from '../Shared/AttributeView';
import { attributeTitle } from '../Shared/identity';
import { useAttributeOptions } from '../Shared/useAttributeOptions';
import type { AttributeSource } from '../Shared/source';
import type { AttributeReference, AttributeResource } from '../Shared/types';

interface InlineAttributeProps<Resource extends AttributeResource> {
  source:AttributeSource<Resource>;
  reference:AttributeReference;
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  editor?:BlockNoteEditor<any, any, any>;
  contentRef?:(node:HTMLElement | null) => void;
  onDisplayChange?:(display:AttributeDisplay) => void;
}

function ResolvedInlineAttribute<Resource extends AttributeResource>({
  source,
  reference,
  editor,
  contentRef,
  onDisplayChange,
}:InlineAttributeProps<Resource>) {
  const type = source.inlineType;
  const resolved = useAttribute(source, reference);
  useColors();
  const { elementRef, setElementRef, options, active, pick, toggleProps } = useAttributeOptions({
    editor,
    source,
    reference,
    resolved,
    onDisplayChange,
    onActivate: () => selectAttributeNode(),
  });

  const inSelection = useIsNodeInSelection(elementRef, editor, type);
  useCloseOptionsOnDeselect(inSelection, options);

  function selectAttributeNode() {
    if (editor && elementRef.current) selectInlineNodeAtDOM(editor, elementRef.current, type);
  }

  function removeAttributeNode() {
    if (!editor || !elementRef.current) return;
    const node = findInlineNodeAtDOM(editor, elementRef.current, type);
    if (node) removeInlineNodeAt(editor, node.position, type);
  }

  return (
    <InlineAttributeFrame
      ref={(node:HTMLElement | null) => {
        setElementRef(node);
        contentRef?.(node);
      }}
      title={attributeTitle(source, resolved, reference)}
      role="button"
      aria-haspopup="menu"
      aria-expanded={options.isOpen}
      $selected={options.isOpen || inSelection}
      data-drag-handle
      {...toggleProps}
    >
      <AttributeView source={source} resolved={resolved} display={reference.display} reference={reference.attribute} />
      {options.isOpen && (
        <AttributeOptionsPopover
          source={source}
          resolved={resolved}
          reference={reference}
          active={active}
          // eslint-disable-next-line react-hooks/refs
          anchorEl={elementRef.current}
          autoFocus={options.takesFocus}
          onClose={options.close}
          onRestoreFocus={() => editor?.focus()}
          onPick={pick}
          onRemove={removeAttributeNode}
        />
      )}
    </InlineAttributeFrame>
  );
}

export function InlineAttribute<Resource extends AttributeResource>(props:InlineAttributeProps<Resource>) {
  const { source, reference, editor, contentRef } = props;
  const [anchorEl, setAnchorEl] = useState<HTMLElement | null>(null);
  const pending = pendingAttributes.get(reference.id);

  if (pending) {
    return (
      <InlineAttributeFrame
        ref={(node:HTMLElement | null) => {
          setAnchorEl(node);
          contentRef?.(node);
        }}
      >
        {anchorEl && (
          <InsertAttributeModal
            source={source}
            anchorEl={anchorEl}
            prefill={source.lastChoice()}
            offersLongText={source.blockType in ((editor?.schema.blockSchema ?? {}) as Record<string, unknown>)}
            onInsert={(choice, kind) => {
              source.rememberChoice(choice);
              pending.onResolve({ choice, kind });
            }}
            onCancel={pending.onCancel}
          />
        )}
      </InlineAttributeFrame>
    );
  }

  // Another collaborator's dialog is still open on it.
  if (isPendingWpid(reference.id)) return <span ref={contentRef} />;

  return <ResolvedInlineAttribute {...props} />;
}
