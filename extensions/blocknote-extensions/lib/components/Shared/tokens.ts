export const NODE_STYLES = {
  bg: 'var(--op-node-bg)',
  radius: 'var(--blocknote-node-radius)',
  gap: '6px',
  padding: {
    xxs: '2.5px 6px',
    xs: '1.5px 6px',
    s: '1.5px 6px',
  },

  fontSize: '12px',

  focusShadow: 'inset 0 0 0 4px var(--blocknote-selection-color)',
  // A gradient, so the fill sits on top of a block's own background color.
  focusFill: 'linear-gradient(var(--blocknote-selection-fill), var(--blocknote-selection-fill))',
  // Inline WPs draw the selection ring mostly inward (so it doesn't cover adjacent characters and
  // the inline WP stays flush at line starts) plus a thin 1px outward band so it reads like a slightly
  // smaller version of the block card ring. Keeping it mostly inset is what removes the need for a
  // horizontal margin that would otherwise indent the inline WP at line starts.
  inlineFocusShadow:
    'inset 0 0 0 2px var(--blocknote-selection-color), 0 0 0 1px var(--blocknote-selection-color)',
} as const;