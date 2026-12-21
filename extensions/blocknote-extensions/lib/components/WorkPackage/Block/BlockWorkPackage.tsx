import type { BlockNoteEditor } from '@blocknote/core';
import { useSelectedBlocks } from '@blocknote/react';
import { useEffect, useRef, useState } from 'react';
import styled from 'styled-components';
import { useWorkPackage } from '../../../hooks/useWorkPackage';
import { useColors } from '../../../services/colors';
import { convertBlockToInlineChip } from '../../../utils/inlineChipActions';
import type { WorkPackage } from '../../../openProjectTypes';
import type { InlineWpSize, BlockWpSize } from '../Shared/types';
import type { BlockWorkPackageProps } from './types';
import { EyeClosedIcon, AlertIcon } from '@primer/octicons-react';
import { BlockCard } from './BlockCard';
import { UnavailableCard } from '../Shared/UnavailableCard';
import { WpOptionsPopover } from '../Shared/OptionsPopover';
import { PendingWorkPackagePopover } from '../Shared/PendingWorkPackagePopover';
import { defaultWpVariables, hideBlockNoteSelectionOverlay, nonSelectableStyles } from '../Shared/atoms';
import { CHIP_STYLES } from '../Shared/tokens';
import { moveCursorAfterBlock } from '../../../utils/cursor';
import { hideSafariPhantomSelection, isGapCursor, selectBlockNode } from '../../../utils/selection';
import { pendingBlockRegistry } from './pendingBlockRegistry';
import { useSuppressFormattingToolbar } from '../../../hooks/useSuppressFormattingToolbar';
import { usePressOutside } from '../../../hooks/usePressOutside';
import { useCloseOptionsOnDeselect } from '../../../hooks/useCloseOptionsOnDeselect';
import { blockDragProps } from '../../../utils/blockDrag';
import { useTapActivation } from '../../../utils/tapActivation';
import { useOptionsHost } from '../../../utils/optionsHost';
import { isKeyboardClick, menuButtonProps } from '../../../utils/a11y';
import { useOptionsMenu } from '../../../hooks/useOptionsMenu';
import { useSelectionAnnouncement } from '../../../hooks/useSelectionAnnouncement';
import { describeLinkedWorkPackage, unavailableKindOf, workPackageLabel } from '../Shared/description';
import { useTranslation } from 'react-i18next';

const Block = styled.div.attrs({ className: 'op-bn-extensions', 'data-testid': 'block-wp-wrapper' })<{ $pending?:boolean; $selected?:boolean }>`
  ${defaultWpVariables}
  background-color: ${({ $pending }) => ($pending ? 'transparent' : 'var(--op-chip-bg)')};
  ${nonSelectableStyles}
  border-radius: ${CHIP_STYLES.radius};
  box-shadow: ${({ $selected, $pending }) => ($selected && !$pending ? CHIP_STYLES.focusShadow : 'none')};
  background-image: ${({ $selected, $pending }) => ($selected && !$pending ? CHIP_STYLES.focusFill : 'none')};
  ${({ $pending }) => $pending && 'position: relative;'}
  ${hideBlockNoteSelectionOverlay}
`;

const BlockCardWrapper = styled.div`
  position: relative;
  display: inline-block;
`;

const UnavailableCardWrapper = styled(BlockCardWrapper)`
  display: block;
  cursor: pointer;
`;

interface BlockProps {
  id:string;
  props:BlockWorkPackageProps;
}

export const BlockWorkPackageComponent = ({
  block,
  editor,
}:{
  block:BlockProps;
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  editor:BlockNoteEditor<any>;
}) => {
  const { t } = useTranslation();
  const cardRef = useRef<HTMLDivElement>(null);
  const [blockEl, setBlockEl] = useState<HTMLDivElement | null>(null);
  // Fetch and cache colors.
  // The hook handles triggering re-renders when data arrives.
  useColors();

  // BlockNote applies ProseMirror-selectednode (and its built-in highlight CSS) only when ProseMirror creates a NodeSelection.
  // When the cursor is in a paragraph above the WP block and the user clicks the block, ProseMirror resolves the click
  // as a TextSelection at the end of that paragraph rather than a NodeSelection on the block. The class is never applied
  // and the highlight never appears. So we draw the border ourselves and hide BlockNote's highlight on the block.
  const selectedBlocks = useSelectedBlocks(editor);
  const isBlockSelected = !isGapCursor(editor) && selectedBlocks.some((b) => b.id === block.id);
  const options = useOptionsMenu();
  useCloseOptionsOnDeselect(isBlockSelected, options);

  useEffect(() => {
    if (!isBlockSelected) return;
    hideSafariPhantomSelection(editor);
    return editor.onSelectionChange(() => hideSafariPhantomSelection(editor));
  }, [isBlockSelected, editor]);

  useSuppressFormattingToolbar(editor, options.isOpen);

  const tapProps = useTapActivation();
  const toggleOptions = (event?:React.MouseEvent) => {
    event?.stopPropagation();
    selectBlockNode(editor, block.id);
    options.toggle(isKeyboardClick(event));
  };

  const workPackageResult = useWorkPackage(block.props.wpid);
  const selectedWorkPackage = workPackageResult.workPackage;

  useEffect(() => {
    if (!selectedWorkPackage) return;
    if (selectedWorkPackage.displayId === block.props.displayId) return;
    editor.updateBlock(block, {
      props: { ...block.props, displayId: selectedWorkPackage.displayId },
    });
  }, [selectedWorkPackage?.displayId]); // eslint-disable-line react-hooks/exhaustive-deps

  const cardSize:BlockWpSize = block.props.size ?? 'm';
  // The stored displayId may be '' (schema default), so ?? is not enough here.
  // eslint-disable-next-line @typescript-eslint/prefer-nullish-coalescing
  const displayId = block.props.displayId || String(block.props.wpid);

  const unavailableKind = unavailableKindOf(workPackageResult);
  const hasOptions = Boolean(block.props.wpid && !workPackageResult.loading && (selectedWorkPackage ?? unavailableKind));

  const optionsHostRef = useOptionsHost(() => {
    if (hasOptions) options.open(true);
  });

  useSelectionAnnouncement(cardRef, editor, describeLinkedWorkPackage(t, displayId, cardSize, selectedWorkPackage, unavailableKind));

  const menuButton = menuButtonProps(workPackageLabel(t, displayId), options.isOpen);

  // Read once into state: the registry entry is dropped on unmount, which
  // StrictMode simulates, and a remount must not lose a filled form.
  const [pendingMode, setPendingMode] = useState(() => pendingBlockRegistry.mode(block.id));

  useEffect(() => {
    return () => { pendingBlockRegistry.delete(block.id); };
  }, [block.id]);

  const resolvePending = () => {
    pendingBlockRegistry.delete(block.id);
    setPendingMode(undefined);
  };

  const handleSelectWorkPackage = (wp:WorkPackage) => {
    resolvePending();
    editor.updateBlock(block, {
      props: { ...block.props, wpid: wp.id, displayId: wp.displayId },
    });
    requestAnimationFrame(() => moveCursorAfterBlock(editor, block.id));
  };

  const handleCancelPending = () => {
    resolvePending();
    // The slash command consumed the paragraph the cursor was in, so cancelling
    // has to put one back and leave the caret where it started.
    const [restored] = editor.insertBlocks([{ type: 'paragraph' }], block, 'before');
    editor.removeBlocks([block]);
    editor.focus();
    if (restored?.id) editor.setTextCursorPosition(restored.id, 'end');
  };

  usePressOutside(cardRef, options.isOpen, options.close);

  const handleConvertToInline = (size:InlineWpSize) => {
    if (!block.props.wpid) return;
    convertBlockToInlineChip(editor, block.id, block.props.wpid, size);
  };

  const handleResizeBlock = (size:BlockWpSize) => {
    editor.updateBlock(block, {
      props: { ...block.props, size },
    });
  };

  const handleRemove = () => {
    editor.removeBlocks([block]);
  };

  const trackBlockElement = (node:HTMLDivElement | null) => {
    if (pendingMode !== undefined || node === null) setBlockEl(node);
    optionsHostRef(node);
  };

  const optionsPopover = (
    <WpOptionsPopover
      wp={selectedWorkPackage ?? undefined}
      displayId={displayId}
      currentSize={undefined}
      currentBlockSize={cardSize}
      // eslint-disable-next-line react-hooks/refs
      anchorEl={cardRef.current}
      autoFocus={options.takesFocus}
      onClose={options.close}
      onRestoreFocus={() => editor.focus()}
      onConvertToInline={handleConvertToInline}
      onConvertToBlock={handleResizeBlock}
      onResizeBlock={handleResizeBlock}
      onRemove={handleRemove}
    />
  );

  return (
    <Block ref={trackBlockElement} $pending={pendingMode !== undefined} $selected={isBlockSelected && Boolean(block.props.wpid)} data-selected={isBlockSelected || undefined} {...blockDragProps(editor, block.id)}>
      <div contentEditable={false}>
        {pendingMode && blockEl && (
          <PendingWorkPackagePopover
            mode={pendingMode}
            anchorEl={blockEl}
            onResolve={handleSelectWorkPackage}
            onCancel={handleCancelPending}
          />
        )}

        {block.props.wpid && (
          <>
            {workPackageResult.loading && (
              <UnavailableCard
                headerKey="unavailableWorkPackage.loading.header"
                messageKey="unavailableWorkPackage.loading.message"
              />
            )}
            {!workPackageResult.loading && (workPackageResult.error ?? workPackageResult.unauthorized) && (
              <UnavailableCardWrapper
                ref={cardRef}
                {...tapProps(toggleOptions)}
              >
                {workPackageResult.error ? (
                  <UnavailableCard
                    icon={<AlertIcon size={16} />}
                    headerKey="unavailableWorkPackage.error.header"
                    messageKey="unavailableWorkPackage.error.message"
                    displayId={displayId}
                    menuButton={menuButton}
                  />
                ) : (
                  <UnavailableCard
                    icon={<EyeClosedIcon size={16} />}
                    headerKey="unavailableWorkPackage.unauthorized.header"
                    messageKey="unavailableWorkPackage.unauthorized.message"
                    displayId={displayId}
                    menuButton={menuButton}
                    linkHeader
                  />
                )}
                {options.isOpen && optionsPopover}
              </UnavailableCardWrapper>
            )}
            {!workPackageResult.loading &&
              !workPackageResult.error &&
              !workPackageResult.unauthorized &&
              selectedWorkPackage && (
                <BlockCardWrapper>
                  <BlockCard
                    ref={cardRef}
                    workPackage={selectedWorkPackage}
                    size={cardSize}
                    linkTitle
                    onActivation={tapProps(toggleOptions)}
                    menuButton={menuButton}
                  />
                  {options.isOpen && optionsPopover}
                </BlockCardWrapper>
              )}
          </>
        )}
      </div>
    </Block>
  );
};
