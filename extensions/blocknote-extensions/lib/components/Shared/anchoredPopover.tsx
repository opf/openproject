import {
  useEffect,
  useLayoutEffect,
  useState,
  type ReactNode,
  type RefObject,
} from 'react';
import { createPortal } from 'react-dom';

const DEFAULT_ANCHOR_OFFSET = 6;
const CLIP_MARGIN = 8;
const MIN_POPOVER_HEIGHT = 80;

export type PopoverSide = 'above' | 'below';

interface VisibleRect {
  top:number;
  left:number;
  right:number;
  bottom:number;
}

const clamp = (value:number, min:number, max:number):number =>
  Math.max(min, Math.min(value, max));

// For an inline node wrapped across lines, getBoundingClientRect() returns the union of
// its line fragments (left edge = start of line). The first fragment is where
// the link actually starts, so anchor to it.
const getAnchorRect = (el:HTMLElement):DOMRect =>
  el.getClientRects()[0] ?? el.getBoundingClientRect();

const isSameRect = (a:VisibleRect, b:VisibleRect):boolean =>
  a.top === b.top && a.left === b.left && a.right === b.right && a.bottom === b.bottom;

const getParentElement = (element:Element):Element | null => {
  if (element.parentElement) return element.parentElement;
  const root = element.getRootNode();
  return root instanceof ShadowRoot ? root.host : null;
};

const getViewportRect = ():VisibleRect => {
  const viewport = window.visualViewport;
  if (viewport?.scale !== 1) {
    return { top: 0, left: 0, right: window.innerWidth, bottom: window.innerHeight };
  }

  // Chromium reads client rects off the layout viewport and Safari off the visual
  // one, so offsetTop fits only one of them; the root's rect fits both.
  const root = document.documentElement.getBoundingClientRect();
  const top = root.top + viewport.pageTop;
  const left = root.left + viewport.pageLeft;

  return { top, left, right: left + viewport.width, bottom: top + viewport.height };
};

// A fixed popover is taken out of the flow, so only the viewport clips it; an
// absolute one is also clipped by every scrolling ancestor above it.
const getVisibleRect = (element:HTMLElement):VisibleRect => {
  const visible = getViewportRect();

  if (getComputedStyle(element).position === 'fixed') return visible;

  for (let parent = getParentElement(element); parent; parent = getParentElement(parent)) {
    const { overflowX, overflowY } = getComputedStyle(parent);
    if (overflowX === 'visible' && overflowY === 'visible') continue;

    const rect = parent.getBoundingClientRect();
    visible.top = Math.max(visible.top, rect.top);
    visible.left = Math.max(visible.left, rect.left);
    visible.right = Math.min(visible.right, rect.right);
    visible.bottom = Math.min(visible.bottom, rect.bottom);
  }

  return visible;
};

const getSpaces = (
  anchorRect:DOMRect,
  visible:VisibleRect,
  offset:number,
):Record<PopoverSide, number> => ({
  above: anchorRect.top - visible.top - offset - CLIP_MARGIN,
  below: visible.bottom - anchorRect.bottom - offset - CLIP_MARGIN,
});

const resolveSide = (preferred:PopoverSide, height:number, spaces:Record<PopoverSide, number>):PopoverSide => {
  if (height <= spaces[preferred]) return preferred;

  return spaces.above >= spaces.below ? 'above' : 'below';
};

// Where the popover lands with no offsets applied, so the styles below can be
// expressed in viewport coordinates whatever the containing block is.
const getOrigin = (popover:HTMLElement):DOMRect => {
  popover.style.bottom = 'auto';
  popover.style.left = '0px';
  popover.style.top = '0px';

  return popover.getBoundingClientRect();
};

const getBottomOrigin = (popover:HTMLElement):DOMRect => {
  popover.style.top = 'auto';
  popover.style.bottom = '0px';

  return popover.getBoundingClientRect();
};

const positionPopover = (
  popover:HTMLElement,
  anchorRect:DOMRect,
  placement:PopoverSide,
  offset:number,
  maxHeight?:number,
  reserveMaxHeight?:boolean,
) => {
  // Undo an earlier run's cap first - the side is chosen from the natural height.
  if (maxHeight !== undefined) popover.style.maxHeight = `${maxHeight}px`;

  const origin = getOrigin(popover);
  const visible = getVisibleRect(popover);
  const spaces = getSpaces(anchorRect, visible, offset);
  const neededHeight = reserveMaxHeight && maxHeight !== undefined ? maxHeight : popover.offsetHeight;
  const side = resolveSide(placement, neededHeight, spaces);

  if (maxHeight !== undefined) {
    const visibleHeight = Math.max(0, visible.bottom - visible.top - CLIP_MARGIN * 2);
    const room = Math.min(visibleHeight, Math.max(MIN_POPOVER_HEIGHT, spaces[side]));
    popover.style.maxHeight = `${Math.min(maxHeight, room)}px`;
  }

  // Read after the cap, or a shortened popover would be placed by its full height.
  const { offsetWidth: width, offsetHeight: height } = popover;

  const anchoredTop = side === 'above'
    ? anchorRect.top - offset - height
    : anchorRect.bottom + offset;

  // Clamping keeps every button reachable where the popover would still cross an edge.
  const left = clamp(anchorRect.left, visible.left + CLIP_MARGIN, visible.right - width - CLIP_MARGIN);
  const top = clamp(anchoredTop, visible.top + CLIP_MARGIN, visible.bottom - height - CLIP_MARGIN);

  popover.style.left = `${left - origin.left}px`;

  if (side === 'above') {
    popover.style.bottom = `${getBottomOrigin(popover).bottom - (top + height)}px`;
  } else {
    popover.style.top = `${top - origin.top}px`;
  }

  return side;
};

export interface AnchoredPopoverOptions {
  anchorEl?:HTMLElement | null;
  popoverRef:RefObject<HTMLElement | null>;
  placement:PopoverSide;
  offset?:number;
  matchAnchorWidth?:boolean;
  maxHeight?:number;
  reserveMaxHeight?:boolean;
  // Any value that changes when the content changes size.
  resizeKey?:unknown;
}

export const useAnchoredPopover = ({
  anchorEl,
  popoverRef,
  placement,
  offset = DEFAULT_ANCHOR_OFFSET,
  matchAnchorWidth = false,
  maxHeight,
  reserveMaxHeight,
  resizeKey,
}:AnchoredPopoverOptions) => {
  const [anchorRect, setAnchorRect] = useState<DOMRect | null>(
    () => (anchorEl ? getAnchorRect(anchorEl) : null)
  );
  const [side, setSide] = useState<PopoverSide>(placement);
  const [visible, setVisible] = useState<VisibleRect>(getViewportRect);

  useEffect(() => {
    if (!anchorEl) return;
    // An inline node rerenders on every editor transaction, and a fresh DOMRect would
    // reposition the popover on each of them.
    const update = () => {
      setAnchorRect((previous) => {
        const next = getAnchorRect(anchorEl);
        return previous && isSameRect(previous, next) ? previous : next;
      });
      setVisible((previous) => {
        const next = getViewportRect();
        return isSameRect(previous, next) ? previous : next;
      });
    };

    update();

    const popover = popoverRef.current;
    let frame = 0;
    if (!popover || getComputedStyle(popover).position === 'fixed') {
      const track = () => {
        update();
        frame = requestAnimationFrame(track);
      };
      frame = requestAnimationFrame(track);
    }

    window.addEventListener('resize', update);
    // A popover opened on a field that is still animating in was measured
    // against a position the anchor has since left.
    window.addEventListener('animationend', update, true);
    window.addEventListener('transitionend', update, true);
    const viewport = window.visualViewport;
    viewport?.addEventListener('resize', update);
    viewport?.addEventListener('scroll', update);
    return () => {
      cancelAnimationFrame(frame);
      window.removeEventListener('resize', update);
      window.removeEventListener('animationend', update, true);
      window.removeEventListener('transitionend', update, true);
      viewport?.removeEventListener('resize', update);
      viewport?.removeEventListener('scroll', update);
    };
  }, [anchorEl, popoverRef]);

  // Position before paint so the popover never flashes at its CSS fallback spot.
  useLayoutEffect(() => {
    const popover = popoverRef.current;
    if (!anchorRect || !popover) return;

    if (matchAnchorWidth) popover.style.width = `${anchorRect.width}px`;

    setSide(positionPopover(popover, anchorRect, placement, offset, maxHeight, reserveMaxHeight));
  }, [anchorRect, visible, placement, offset, popoverRef, matchAnchorWidth, maxHeight, reserveMaxHeight, resizeKey]);

  return { side };
};

export const PopoverPortal = ({
  anchorEl,
  children,
}:{ anchorEl?:HTMLElement | null; children:ReactNode }) => {
  if (!anchorEl) return <>{children}</>;
  return createPortal(children, anchorEl.closest('.bn-container') ?? document.body);
};
