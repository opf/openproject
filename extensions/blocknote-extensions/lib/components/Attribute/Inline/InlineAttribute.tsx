import { useState } from 'react';
import type { BlockNoteEditor } from '@blocknote/core';
import { isPendingWpid } from '../../../utils/pending';
import { BLOCK_WP_ATTRIBUTE_TYPE, INLINE_WP_ATTRIBUTE_TYPE } from '../../../utils/nodeTypes';
import { findInlineNodeAtDOM, removeInlineNodeAt, selectInlineNodeAtDOM } from '../../../utils/inlineActions';
import { useColors } from '../../../services/colors';
import { useIsNodeInSelection } from '../../../hooks/useIsNodeInSelection';
import { useCloseOptionsOnDeselect } from '../../../hooks/useCloseOptionsOnDeselect';
import type { AttributeDisplay } from '../Shared/display';
import { useWorkPackageAttribute } from '../WorkPackage/useWorkPackageAttribute';
import { pendingAttributes } from '../Shared/pending';
import { lastChoice, rememberChoice } from '../Shared/lastChoice';
import { InsertAttributeModal } from '../Shared/InsertAttributeModal';
import { AttributeOptionsPopover } from '../Shared/AttributeOptionsPopover';
import { InlineAttributeFrame } from '../Shared/atoms';
import { attributeTitle, AttributeView } from '../Shared/AttributeView';
import { useAttributeOptions } from '../Shared/useAttributeOptions';
import type { AttributeProps } from '../Shared/types';

interface InlineAttributeProps {
  content:AttributeProps;
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  editor?:BlockNoteEditor<any, any, any>;
  contentRef?:(node:HTMLElement | null) => void;
  onDisplayChange?:(display:AttributeDisplay) => void;
}

function ResolvedAttributeInline({ content, editor, contentRef, onDisplayChange }:InlineAttributeProps) {
  const { wpid, displayId, attribute, display } = content;
  const resolved = useWorkPackageAttribute(wpid, attribute, display);
  useColors();
  const { elementRef, setElementRef, options, active, pick, toggleProps } = useAttributeOptions({
    editor,
    content,
    resolved,
    onDisplayChange,
    onActivate: () => selectAttributeNode(),
  });

  const inSelection = useIsNodeInSelection(elementRef, editor, INLINE_WP_ATTRIBUTE_TYPE);
  useCloseOptionsOnDeselect(inSelection, options);

  function selectAttributeNode() {
    if (editor && elementRef.current) selectInlineNodeAtDOM(editor, elementRef.current, INLINE_WP_ATTRIBUTE_TYPE);
  }

  function removeAttributeNode() {
    if (!editor || !elementRef.current) return;
    const node = findInlineNodeAtDOM(editor, elementRef.current, INLINE_WP_ATTRIBUTE_TYPE);
    if (node) removeInlineNodeAt(editor, node.position, INLINE_WP_ATTRIBUTE_TYPE);
  }

  return (
    <InlineAttributeFrame
      ref={(node:HTMLElement | null) => {
        setElementRef(node);
        contentRef?.(node);
      }}
      title={attributeTitle(resolved, displayId)}
      role="button"
      aria-haspopup="menu"
      aria-expanded={options.isOpen}
      $selected={options.isOpen || inSelection}
      data-drag-handle
      {...toggleProps}
    >
      <AttributeView resolved={resolved} display={display} reference={attribute} />
      {options.isOpen && (
        <AttributeOptionsPopover
          resolved={resolved}
          displayId={displayId}
          reference={attribute}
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

export function InlineAttribute({ content, editor, contentRef, onDisplayChange }:InlineAttributeProps) {
  const [anchorEl, setAnchorEl] = useState<HTMLElement | null>(null);
  const pending = pendingAttributes.get(content.wpid);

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
            anchorEl={anchorEl}
            prefill={lastChoice()}
            offersLongText={BLOCK_WP_ATTRIBUTE_TYPE in ((editor?.schema.blockSchema ?? {}) as Record<string, unknown>)}
            onInsert={(choice, kind) => {
              rememberChoice(choice);
              pending.onResolve({ choice, kind });
            }}
            onCancel={pending.onCancel}
          />
        )}
      </InlineAttributeFrame>
    );
  }

  // Another collaborator's dialog is still open on it.
  if (isPendingWpid(content.wpid)) return <span ref={contentRef} />;

  return <ResolvedAttributeInline content={content} editor={editor} contentRef={contentRef} onDisplayChange={onDisplayChange} />;
}
