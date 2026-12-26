import { useEffect, useRef, useState } from 'react';
import { useWorkPackage } from '../../../hooks/useWorkPackage';
import { useWorkPackagePreview } from '../../../hooks/useWorkPackagePreview';
import { useColors } from '../../../services/colors';
import { InlineBase, InlineWpFrame } from './layouts';
import { WorkPackageId } from '../Shared/atoms';
import { InlineWpXXS, InlineWpXS, InlineWpS } from './InlineWpSizes';
import { UnavailableInlineWorkPackage } from './UnavailableInlineWorkPackage';
import { PendingWorkPackagePopover } from '../Shared/PendingWorkPackagePopover';
import { WpOptionsPopover } from '../Shared/OptionsPopover';
import { WpPreviewPopover } from '../Shared/PreviewPopover';
import { pendingWorkPackages } from './pending';
import type { InlineWpSize } from '../Shared/types';
import {
  findInlineNodeAtDOM,
  selectInlineNodeAtDOM,
  removeInlineNodeAt,
  promoteInlineWpToBlockAt,
} from '../../../utils/inlineActions';
import { BlockCard } from '../Block/BlockCard';
import { useTranslation } from 'react-i18next';
import { useIsNodeInSelection } from '../../../hooks/useIsNodeInSelection';
import { useSuppressFormattingToolbar } from '../../../hooks/useSuppressFormattingToolbar';
import { useOptionsMenu } from '../../../hooks/useOptionsMenu';
import { useSelectionAnnouncement } from '../../../hooks/useSelectionAnnouncement';
import { useTapActivation } from '../../../utils/tapActivation';
import { useOptionsHost } from '../../../utils/optionsHost';
import { isKeyboardClick, menuButtonProps } from '../../../utils/a11y';
import { describeLinkedWorkPackage, unavailableKindOf, workPackageLabel } from '../Shared/description';
import { usePressOutside } from '../../../hooks/usePressOutside';
import { useCloseOptionsOnDeselect } from '../../../hooks/useCloseOptionsOnDeselect';
import type { BlockNoteEditor } from '@blocknote/core';

export interface InlineWorkPackageProps {
  inlineContent:{ props:{ wpid:string; size:string; displayId:string } };
  contentRef:(node:HTMLElement | null) => void;
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  editor?:BlockNoteEditor<any, any, any>;
  // Provided by BlockNote's node view; updates exactly this node instance.
  updateInlineContent?:(update:{
    type:'openProjectWorkPackageInline';
    props:{ wpid:string; size:string; displayId:string };
  }) => void;
}

export const InlineWorkPackage = ({ inlineContent, contentRef, editor, updateInlineContent }:InlineWorkPackageProps) => {
  const { t } = useTranslation();
  const rawWpid = inlineContent.props.wpid;
  const displayId = inlineContent.props.displayId || rawWpid;
  const size = (inlineContent.props.size ?? 's') as InlineWpSize;

  const pending = pendingWorkPackages.get(rawWpid);
  const wpid = pending === undefined && rawWpid ? Number(rawWpid) : undefined;

  useColors();

  const { workPackage: wp, loading, unauthorized, error } = useWorkPackage(wpid);

  useEffect(() => {
    if (!wp || !updateInlineContent) return;
    if (wp.displayId === inlineContent.props.displayId) return;
    updateInlineContent({ type: 'openProjectWorkPackageInline', props: { ...inlineContent.props, displayId: wp.displayId } });
  }, [wp?.displayId]); // eslint-disable-line react-hooks/exhaustive-deps

  const options = useOptionsMenu();
  const inlineWpRef = useRef<HTMLElement | null>(null);
  const [inlineWpEl, setInlineWpEl] = useState<HTMLElement | null>(null);

  const preview = useWorkPackagePreview({
    enabled: size === 'xxs',
    suppressed: options.isOpen,
    // The indicator shows the preview instead of the options menu, not over it.
    onOpen: options.close,
  });
  const { previewOpen, closePreview, triggerProps, cardProps } = preview;

  const isEditorSelected = useIsNodeInSelection(inlineWpRef, editor);
  useCloseOptionsOnDeselect(isEditorSelected, options);

  useSuppressFormattingToolbar(editor, options.isOpen || previewOpen);

  const unavailableKind = unavailableKindOf({ unauthorized, error });
  const hasOptions = Boolean(wpid && (wp ?? unavailableKind));

  const optionsHostRef = useOptionsHost(() => {
    if (!hasOptions) return;
    closePreview();
    options.open(true);
  });

  useSelectionAnnouncement(inlineWpRef, editor, describeLinkedWorkPackage(t, displayId, size, wp, unavailableKind));

  const setRef = (node:HTMLElement | null) => {
    inlineWpRef.current = node;
    if (pending || node === null) setInlineWpEl(node);
    optionsHostRef(node);
    contentRef(node);
  };

  const selectWorkPackageNode = () => {
    if (!editor || !inlineWpRef.current) return;
    selectInlineNodeAtDOM(editor, inlineWpRef.current);
    editor.getExtension('formattingToolbar')?.store?.setState(false);
  };

  const toggleOptions = (takesFocus:boolean) => {
    closePreview();
    options.toggle(takesFocus);
    selectWorkPackageNode();
  };

  const tapProps = useTapActivation();
  // The closure is handed to the element, not run while rendering.
  // eslint-disable-next-line react-hooks/refs
  const onInlineWpActivation = tapProps((event) => {
    event?.preventDefault();
    event?.stopPropagation();
    toggleOptions(isKeyboardClick(event));
  });

  usePressOutside(inlineWpRef, options.isOpen || previewOpen, () => {
    options.close();
    closePreview();
  });

  const optionsPopover = (
    <WpOptionsPopover
      wp={wp ?? undefined}
      displayId={displayId}
      currentSize={size}
      // eslint-disable-next-line react-hooks/refs
      anchorEl={inlineWpRef.current}
      autoFocus={options.takesFocus}
      onClose={options.close}
      onRestoreFocus={() => editor?.focus()}
      onResize={(newSize) => {
        updateInlineContent?.({ type: 'openProjectWorkPackageInline', props: { ...inlineContent.props, size: newSize } });
      }}
      onConvertToBlock={(blockSize) => {
        if (!editor || !inlineWpRef.current) return;
        const inlineWp = findInlineNodeAtDOM(editor, inlineWpRef.current);
        if (inlineWp) promoteInlineWpToBlockAt(editor, inlineWp.position, blockSize);
      }}
      onRemove={() => {
        if (!editor || !inlineWpRef.current) return;
        const inlineWp = findInlineNodeAtDOM(editor, inlineWpRef.current);
        if (inlineWp) removeInlineNodeAt(editor, inlineWp.position);
      }}
    />
  );

  if (pending) {
    return (
      <InlineWpFrame ref={setRef}>
        {inlineWpEl && (
          <PendingWorkPackagePopover
            mode={pending.mode}
            initialSubject={pending.initialSubject}
            anchorEl={inlineWpEl}
            onResolve={pending.onResolve}
            onCancel={pending.onCancel}
          />
        )}
      </InlineWpFrame>
    );
  }

  // Loading
  if (wpid && loading) {
    return (
      <InlineWpFrame ref={setRef} selected={isEditorSelected} data-drag-handle>
        <InlineBase>
          <WorkPackageId as="span" $compact>#{wpid}…</WorkPackageId>
        </InlineBase>
      </InlineWpFrame>
    );
  }

  // Resolved
  if (wpid && wp) {
    // Hidden while the options menu is open so the two popovers never stack.
    const showPreview = size === 'xxs' && previewOpen && !options.isOpen;
    const menuButton = menuButtonProps(workPackageLabel(t, wp.displayId), options.isOpen);

    return (
      <InlineWpFrame
        data-drag-handle
        ref={setRef}
        selected={options.isOpen || isEditorSelected}
        {...triggerProps}
        {...onInlineWpActivation}
      >
        {size === 'xxs' && <InlineWpXXS wp={wp} preview={preview} menuButton={menuButton} />}
        {size === 'xs' && <InlineWpXS wp={wp} menuButton={menuButton} />}
        {size === 's' && <InlineWpS wp={wp} menuButton={menuButton} />}

        {showPreview && (
          <WpPreviewPopover
            // eslint-disable-next-line react-hooks/refs
            anchorEl={inlineWpRef.current}
            {...cardProps}
          >
            <BlockCard workPackage={wp} size="m" linkTitle />
          </WpPreviewPopover>
        )}

        {options.isOpen && optionsPopover}
      </InlineWpFrame>
    );
  }

  // Unavailable: the work package exists but this user cannot see it, or the fetch failed
  if (wpid && unavailableKind) {
    return (
      <UnavailableInlineWorkPackage
        kind={unavailableKind}
        size={size}
        displayId={displayId}
        setRef={setRef}
        // eslint-disable-next-line react-hooks/refs
        anchorEl={inlineWpRef.current}
        selected={options.isOpen || isEditorSelected}
        optionsOpen={options.isOpen}
        preview={preview}
        onActivation={onInlineWpActivation}
        optionsPopover={options.isOpen && optionsPopover}
      />
    );
  }

  // Unknown / transitional
  if (wpid) {
    return (
      <InlineWpFrame ref={setRef} data-drag-handle selected={isEditorSelected} style={{ opacity: 0.6 }}>
        <InlineBase>
          <WorkPackageId as="span" $compact>#{wpid}</WorkPackageId>
        </InlineBase>
      </InlineWpFrame>
    );
  }

  return <InlineWpFrame ref={setRef} />;
};
