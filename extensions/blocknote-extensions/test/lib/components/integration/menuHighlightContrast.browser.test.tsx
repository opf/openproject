import { describe, it, expect } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { renderEditor } from '../../../helpers/renderEditor';
import {
  insertInlineWorkPackageViaSlashMenu,
  openEditorAndType,
  openInlineWorkPackageSizeMenu,
} from '../../../helpers/editorHelpers';

const WCAG_AA_TEXT_CONTRAST = 4.5;

type Rgb = [number, number, number];

function parseRgb(color:string):Rgb {
  const [red, green, blue] = color.match(/[\d.]+/g)!.map(Number);
  return [red, green, blue];
}

// Paints a translucent highlight onto the menu surface it is drawn on.
function blend([red, green, blue, alpha = 1]:number[], [baseRed, baseGreen, baseBlue]:Rgb):Rgb {
  return [
    red * alpha + baseRed * (1 - alpha),
    green * alpha + baseGreen * (1 - alpha),
    blue * alpha + baseBlue * (1 - alpha),
  ];
}

function relativeLuminance(rgb:Rgb) {
  const [red, green, blue] = rgb.map((channel) => {
    const value = channel / 255;
    return value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
}

function contrastOf(item:Element, surface:Element) {
  const surfaceColor = parseRgb(getComputedStyle(surface).backgroundColor);
  const itemBackground = getComputedStyle(item).backgroundColor.match(/[\d.]+/g)!.map(Number);
  const background = relativeLuminance(blend(itemBackground, surfaceColor));
  const text = relativeLuminance(parseRgb(getComputedStyle(item).color));
  return (Math.max(background, text) + 0.05) / (Math.min(background, text) + 0.05);
}

function switchToDarkScheme() {
  page.getByRole('textbox').element().closest('[data-color-scheme]')!
    .setAttribute('data-color-scheme', 'dark');
}

const optionsPopover = () => page.getByTestId('popover-content').element();
const sizeMenu = () => page.getByTestId('size-menu').element();

describe.each(['light', 'dark'])('Highlighted menu items in %s mode', (scheme) => {
  const applyScheme = () => {
    if (scheme === 'dark') switchToDarkScheme();
  };

  it('keeps the hovered options popover item readable', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();
    await openInlineWorkPackageSizeMenu();
    applyScheme();

    const changeSize = page.getByTitle('Change size');
    await userEvent.hover(changeSize);

    expect(contrastOf(changeSize.element(), optionsPopover())).toBeGreaterThanOrEqual(WCAG_AA_TEXT_CONTRAST);
  });

  it('keeps the active size readable', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();
    await openInlineWorkPackageSizeMenu();
    applyScheme();

    const activeSize = page.getByRole('menuitemradio', { checked: true }).element();

    expect(contrastOf(activeSize, sizeMenu())).toBeGreaterThanOrEqual(WCAG_AA_TEXT_CONTRAST);
  });

  it('keeps the hovered size readable', async () => {
    renderEditor();
    await insertInlineWorkPackageViaSlashMenu();
    await openInlineWorkPackageSizeMenu();
    applyScheme();

    const compactCard = page.getByRole('menuitemradio', { name: 'Compact card', exact: true });
    await userEvent.hover(compactCard);

    expect(contrastOf(compactCard.element(), sizeMenu())).toBeGreaterThanOrEqual(WCAG_AA_TEXT_CONTRAST);
  });

  it('keeps the highlighted hash menu row readable', async () => {
    renderEditor();
    await openEditorAndType('#Fix');
    await expect.element(page.getByText('Add dark mode')).toBeVisible();
    applyScheme();

    const highlightedRow = document.querySelector('.op-bn-hash-menu-item')!;
    const hashMenu = highlightedRow.closest('.op-bn-hash-menu')!;

    expect(contrastOf(highlightedRow, hashMenu)).toBeGreaterThanOrEqual(WCAG_AA_TEXT_CONTRAST);
  });
});
