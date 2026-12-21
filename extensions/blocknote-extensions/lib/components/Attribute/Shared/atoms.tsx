import styled, { css } from 'styled-components';
import { NODE_STYLES } from '../../WorkPackage/Shared/tokens';
import {
  colorDotStyles,
  defaultWpVariables,
  hideBlockNoteSelectionOverlay,
  nonSelectableStyles,
  WorkPackageId,
  WorkPackageType,
} from '../../WorkPackage/Shared/atoms';
import { FieldLabel, PickerControl, roomForActions, truncateStyles } from '../../Shared/atoms';

// Drawn inward, so that it adds nothing to the height.
const ATTRIBUTE_BORDER = 'inset 0 0 0 1px var(--borderColor-default, #d1d9e0)';
const ATTRIBUTE_TEXT_SIZE = '14px';

export const MutedText = styled.span`
  color: var(--op-wp-meta-color);
`;

export const AttributeSurface = styled.span.attrs({
  className: 'op-bn-wp-attribute',
})`
  ${defaultWpVariables}
  ${nonSelectableStyles}
  display: inline;
  padding: ${NODE_STYLES.padding.s};
  border-radius: ${NODE_STYLES.radius};
  box-shadow: ${ATTRIBUTE_BORDER};
  background: var(--bn-colors-editor-background, #ffffff);
  color: var(--bn-colors-editor-text);
  /*  Sized like an inline work package: the box from the small font, the text set larger inside.  */
  font-size: ${NODE_STYLES.fontSize};
  box-decoration-break: clone;
  -webkit-box-decoration-break: clone;
  overflow-wrap: anywhere;

  ${MutedText} {
    font-size: ${ATTRIBUTE_TEXT_SIZE};
  }
`;

export const InlineAttributeFrame = styled(AttributeSurface).attrs({ contentEditable: false })<{ $selected?:boolean }>`
  position: relative;
  cursor: pointer;
  box-shadow: ${({ $selected }) => ($selected ? NODE_STYLES.inlineFocusShadow : ATTRIBUTE_BORDER)};
  ${hideBlockNoteSelectionOverlay}
`;

export const AttributeLabelText = styled.span`
  font-size: ${ATTRIBUTE_TEXT_SIZE};
  font-weight: 600;
`;

export const AttributeValueText = styled.span`
  font-size: ${ATTRIBUTE_TEXT_SIZE};
`;

export const AttributeFieldLabel = styled(FieldLabel)<{ $disabled:boolean }>`
  color: ${({ $disabled }) => ($disabled ? 'var(--op-create-wp-muted)' : 'var(--op-create-wp-text)')};
`;

// Tripled to outweigh the doubled rules the control shares with the form.
export const DisabledControl = styled(PickerControl)`
  &&&:disabled {
    background: var(--op-create-wp-neutral);
    color: var(--op-create-wp-muted);
    cursor: not-allowed;
    opacity: 1;
  }
`;

// Doubled to drop the button chrome OpenProject gives every button.
export const LinkButton = styled.button.attrs({ type: 'button' })`
  && {
    padding: 0;
    border: none;
    background: none;
    color: var(--op-create-wp-link);
    font: inherit;
    cursor: pointer;
  }

  &&:hover {
    text-decoration: underline;
  }
`;

export const PrefillNote = styled.div`
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--spacer-m);
  margin-bottom: var(--spacer-l);
  font-size: 13px;
  color: var(--op-create-wp-muted);

  & > span {
    display: flex;
    align-items: center;
    gap: var(--spacer-s);
  }
`;

export const DisplayOptions = styled.div.attrs({ role: 'radiogroup' })`
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 2px;
  padding: 3px;
  border-radius: var(--bn-border-radius-medium, 8px);
  background: var(--op-create-wp-neutral);
`;

export const DisplayOption = styled.button.attrs({ type: 'button', role: 'radio' })<{ $active:boolean }>`
  && {
    padding: 6px var(--spacer-m);
    border: 1px solid ${({ $active }) => ($active ? 'var(--op-create-wp-control-border)' : 'transparent')};
    border-radius: var(--bn-border-radius-small, 6px);
    background: ${({ $active }) => ($active ? 'var(--op-create-wp-surface)' : 'transparent')};
    color: ${({ $active }) => ($active ? 'var(--op-create-wp-text)' : 'var(--op-create-wp-muted)')};
    font-family: inherit;
    font-size: 13px;
    font-weight: ${({ $active }) => ($active ? 600 : 500)};
    cursor: pointer;
  }
`;

export const PreviewLabel = styled.div`
  margin-bottom: var(--spacer-s);
  font-size: 12px;
  color: var(--op-create-wp-muted);
`;

export const PreviewBox = styled.div`
  display: flex;
  align-items: center;
  min-height: 44px;
  line-height: 1.6;
  overflow-wrap: anywhere;
  padding: var(--spacer-m) var(--spacer-l);
  border: 1px solid var(--op-create-wp-border);
  border-radius: var(--bn-border-radius-small, 6px);
  background: var(--op-create-wp-neutral);
  font-size: 14px;
`;

export const PreviewPlaceholder = styled.span`
  color: var(--op-create-wp-placeholder);
  font-size: 13px;
`;

/*  The share is a flex-basis: as a width it would also size the selected text
    and cut the type short again. cqi needs the field layer or the list row,
    which are size containers.  */
export const WorkPackageReference = styled.span`
  display: inline-flex;
  align-items: baseline;
  gap: var(--spacer-m);
  flex: 1 0 40cqi;
  min-width: 0;
  max-width: max-content;
  white-space: nowrap;

  ${WorkPackageId} {
    flex-shrink: 0;
    font-size: inherit;
  }

  ${WorkPackageType} {
    ${truncateStyles}
    min-width: 0;
    font-size: 0.8em;
  }
`;

// Drawn over the empty field: a plain input cannot color the type.
export const SelectedWorkPackage = styled.span<{ $actions:number }>`
  position: absolute;
  inset: 0 ${({ $actions }) => roomForActions($actions)} 0 calc(var(--spacer-l) + 1px);
  display: flex;
  align-items: center;
  overflow: hidden;
  pointer-events: none;
  font-size: 14px;
  color: var(--op-create-wp-text);
  container-type: inline-size;
`;

// Marked like selected text while focused: typing replaces it.
export const SelectedText = styled.span<{ $marked:boolean }>`
  display: inline-flex;
  align-items: center;
  gap: var(--spacer-m);
  min-width: 0;
  max-width: 100%;

  ${({ $marked }) => $marked && css`
    background: Highlight;

    &, & * {
      color: HighlightText !important;
    }
  `}
`;

export const SelectedSubject = styled.span`
  ${truncateStyles}
  min-width: 0;
`;

export const BlockAttributeFrame = styled.div.attrs({
  className: 'op-bn-wp-attribute-block',
  contentEditable: false,
})<{ $selected?:boolean }>`
  ${defaultWpVariables}
  ${nonSelectableStyles}
  position: relative;
  padding: var(--spacer-m) var(--spacer-l);
  border: 1px solid var(--borderColor-default, #d1d9e0);
  border-radius: ${NODE_STYLES.radius};
  color: var(--bn-colors-editor-text);
  cursor: pointer;
  box-shadow: ${({ $selected }) => ($selected ? NODE_STYLES.focusShadow : 'none')};
  background-image: ${({ $selected }) => ($selected ? NODE_STYLES.focusFill : 'none')};
  ${hideBlockNoteSelectionOverlay}
`;

export const AttributeBlockTitle = styled.div`
  font-size: 13px;
  font-weight: 600;

  & + * {
    margin-top: var(--spacer-s);
  }
`;

export const AttributeBlockBody = styled.div`
  font-size: 13px;
  line-height: 1.6;
  overflow-wrap: anywhere;

  & > :first-child {
    margin-top: 0;
  }

  & > :last-child {
    margin-bottom: 0;
  }

  img {
    max-width: 100%;
  }
`;

export const BlockPreview = styled(BlockAttributeFrame)`
  flex: 1;
  min-width: 0;
  max-height: 160px;
  overflow-y: auto;
  background: var(--op-create-wp-surface);
  cursor: default;
`;

export const MenuAnchor = styled.span`
  position: absolute;
  inset: 0 0 auto;
  height: 0;
`;

// Keeps a dot or an avatar on the line of what it marks.
export const Unbroken = styled.span`
  white-space: nowrap;
`;

export const ValueDot = styled.span.attrs({ className: 'op-bn-wp-attribute--dot' })<{ $color:string }>`
  ${colorDotStyles('0.5em')}
  display: inline-block;
  margin-right: 0.25em;
  vertical-align: middle;
`;

export const AvatarSlot = styled.span`
  position: relative;
  padding-left: 1.05em;
  margin-right: 0.3em;
  font-size: ${NODE_STYLES.fontSize};
`;

export const Avatar = styled.span.attrs({ className: 'op-bn-wp-attribute--avatar', 'aria-hidden': true })<{ $color:string }>`
  position: absolute;
  top: 1px;
  bottom: 1px;
  left: 0;
  aspect-ratio: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  border-radius: 50%;
  overflow: hidden;
  background: ${({ $color }) => $color};
  color: #ffffff;
  font-weight: 600;
  line-height: 1;

  &::before {
    content: attr(data-initials);
    font-size: 0.6em;
  }
`;

export const AvatarPicture = styled.img<{ $loaded:boolean }>`
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  object-fit: cover;
  visibility: ${({ $loaded }) => ($loaded ? 'visible' : 'hidden')};
`;
