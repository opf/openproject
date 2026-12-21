import { css } from 'styled-components';
import styled from 'styled-components';
import { NODE_STYLES } from '../../Shared/tokens';
import {
  nodeVariables,
  hideBlockNoteSelectionOverlay,
  nonSelectableStyles,
} from '../../Shared/styles';

const inlineBaseStyles = css`
  display: inline;
  border-radius: ${NODE_STYLES.radius};
  background: ${NODE_STYLES.bg};
  font-size: ${NODE_STYLES.fontSize};
  box-decoration-break: clone;
  -webkit-box-decoration-break: clone;

  & > * {
    vertical-align: baseline;
  }

  & > *:not(:last-child) {
    margin-right: ${NODE_STYLES.gap};
  }
`;

export const InlineBaseXXS = styled.span.attrs({ className: 'op-bn-inline-wp-base' })`
  ${inlineBaseStyles}
  padding: ${NODE_STYLES.padding.xxs};
`;

export const InlineBaseXS = styled.span.attrs({ className: 'op-bn-inline-wp-base' })`
  ${inlineBaseStyles}
  padding: ${NODE_STYLES.padding.xs};
`;

export const InlineBaseS = styled.span.attrs({ className: 'op-bn-inline-wp-base' })`
  ${inlineBaseStyles}
  padding: ${NODE_STYLES.padding.s};
`;

export const InlineBase = InlineBaseS;

export const InlineWpFrame = styled.span.attrs({
  className: 'op-bn-inline-wp',
  contentEditable: false,
})<{ selected?:boolean }>`
  ${nodeVariables}
  display: inline;
  cursor: pointer;
  ${nonSelectableStyles}
  ${hideBlockNoteSelectionOverlay}
  border-radius: ${NODE_STYLES.radius};
  position: relative;
  line-height: 1;

  &:active {
    cursor: grabbing;
  }

  ${({ selected }) =>
    selected &&
    css`
      & > .op-bn-inline-wp-base {
        box-shadow: ${NODE_STYLES.inlineFocusShadow};
      }
    `}
`;
