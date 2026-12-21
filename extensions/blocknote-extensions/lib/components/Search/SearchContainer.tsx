import styled from 'styled-components';
import { defaultWpVariables, menuSurfaceStyles } from '../WorkPackage/Shared/atoms';
import { FLOATING_Z_INDEX } from '../../utils/zIndex';

export const SEARCH_INPUT_ID = 'op-bn-wp-search-input';

/**
 * Popover surface for the work package search UI, overlaying the pending inline WP or block
 * it belongs to. Positioned by useAnchoredPopover whenever an anchor element is known.
 *
 * Above its anchor the surface is pinned by its bottom edge, so reversing the
 * column grows the results upwards and leaves the input next to the anchor.
 */
export const SearchContainer = styled.div.attrs({
  className: 'op-bn-search',
})<{ $flipped:boolean }>`
  ${defaultWpVariables}
  position: absolute;
  z-index: ${FLOATING_Z_INDEX.search};
  top: 1.6em;
  left: 0;
  display: flex;
  flex-direction: ${({ $flipped }) => ($flipped ? 'column-reverse' : 'column')};
  gap: var(--spacer-m);
  overflow: hidden;
  width: 400px;
  padding: var(--spacer-m) var(--spacer-xl);
  ${menuSurfaceStyles}
  box-shadow: var(--bn-shadow-medium);
  border-radius: var(--bn-border-radius-large);
  line-height: 1.5;
`;

export const SearchHeader = styled.div.attrs({
  className: 'op-bn-search--header',
})`
  display: flex;
  flex-direction: column;
`;

export const SearchLabel = styled.label.attrs({
  className: 'op-bn-search--label',
  htmlFor: SEARCH_INPUT_ID,
})`
  font-weight: normal !important;
`;

export const SearchIconWrapper = styled.div`
  display: flex;
  align-items: center;
  flex-shrink: 0;
  color: var(--bn-colors-editor-text, #333);
`;

export const SearchInput = styled.input.attrs({
  id: SEARCH_INPUT_ID,
})`
  width: 100%;
  padding: var(--spacer-m) var(--spacer-l);
  border: none !important;
  outline: none !important;
  box-shadow: none !important;
  appearance: none;
  background: transparent;
  color: var(--bn-colors-editor-text, #333);
  font-size: 0.9em;
  box-sizing: border-box;
`;

export const SearchMessage = styled.div.attrs({
  className: 'op-bn-search--message',
  role: 'status',
})`
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: var(--spacer-m);
  padding: var(--spacer-m) var(--spacer-l);
  font-size: 0.85em;
  color: var(--bn-colors-highlights-gray-text, #888);
`;

export const SearchResults = styled.div.attrs({
  className: 'op-bn-search--results',
})`
  display: flex;
  flex-direction: column;
  gap: var(--spacer-m);
  min-height: 0;

  &:empty {
    display: none;
  }
`;

export const DropdownList = styled.div`
  min-height: 0;
  overflow-y: auto;
  overscroll-behavior: contain;
`;

export const DropdownItem = styled.div.attrs<{
  $selected:boolean;
  'data-testid'?:string;
}>({
  'data-testid': 'dropdown-item',
})<{
  $selected:boolean;
}>`
  /*  The pointer moves the focus, so hovering needs no mark of its own: one
      would linger on the row the keys have since left.  */
  background-color: ${({ $selected }) =>
    $selected ? 'var(--op-item-hover-bg)' : 'transparent'};
  border-radius: var(--bn-border-radius-small);
  margin: var(--spacer-s) 0;
  padding: 0 var(--spacer-m);
  cursor: pointer;
`;