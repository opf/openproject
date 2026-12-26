import styled, { css } from 'styled-components';
import { WorkPackageId, WorkPackageType } from '../../WorkPackage/Shared/atoms';
import { roomForActions, truncateStyles } from '../../Shared/atoms';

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
