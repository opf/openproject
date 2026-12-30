import { describe, it, expect, onTestFinished } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { http } from 'msw';
import { worker } from '../../../mocks/browser';
import { mockWorkPackage, workPackageCollection } from '../../../mocks/handlers';
import { renderEditor, renderEditorInShadowDom } from '../../../helpers/renderEditor';
import {
  formattingToolbarVisible,
  openBlockCardPopover,
  openInlineWorkPackagePopover,
} from '../../../helpers/editorHelpers';
import { selectBlockNode } from '../../../../lib/utils/selection';

const NEXT_LINE = 'next line';

const inlineWpDocumentOfSize = (size:'xxs' | 'xs' | 's') => [
  {
    type: 'paragraph',
    content: [
      'before ',
      { type: 'openProjectWorkPackageInline', props: { wpid: '123', size, displayId: '123' } },
    ],
  },
  { type: 'paragraph', content: NEXT_LINE },
];

const inlineWpDocument = inlineWpDocumentOfSize('s');

const blockDocument = [
  { type: 'paragraph', content: 'above' },
  { type: 'openProjectWorkPackageBlock', props: { wpid: 123, size: 'm', displayId: '123' } },
];

// Placed through the editor: a caret the browser moves natively reaches
// ProseMirror only after a key pressed straight after it has been handled.
// The inline WP shows "#123" for a moment before it starts loading, while it has no options yet.
async function waitForLoadedInlineWp() {
  await expect.element(page.getByRole('button', { name: 'Work package #123' })).toBeVisible();
}

function putCaretBehindInlineWp(editor:any) {
  editor.focus();
  editor.setTextCursorPosition(editor.document[0], 'end');
}

async function renderInlineWpWithCaretBehindIt(initialContent = inlineWpDocument) {
  let editor:any;
  renderEditor({ initialContent, onEditor: (created) => { editor = created; } });
  await waitForLoadedInlineWp();

  putCaretBehindInlineWp(editor);
}

async function selectInlineWpWithKeyboard(initialContent = inlineWpDocument) {
  await renderInlineWpWithCaretBehindIt(initialContent);
  await userEvent.keyboard('{ArrowLeft}');
}

const optionsMenu = () => page.getByRole('menu', { name: 'Options for work package #123' });
const openItem = () => page.getByRole('menuitem', { name: 'Open work package #123 in new tab' });
const sizeItem = () => page.getByRole('menuitem', { name: /^Change size/ });
const removeItem = () => page.getByRole('menuitem', { name: 'Remove work package' });
const liveRegion = () => document.querySelector('.op-bn-live-region');
const firstParagraphText = () => document.querySelector('.bn-inline-content')?.textContent;

async function openOptionsWithKeyboard() {
  await selectInlineWpWithKeyboard();
  await userEvent.keyboard('{Enter}');
  await expect.element(openItem()).toHaveFocus();
}

describe('Work package keyboard access - selecting an inline WP', () => {
  it('selects the inline WP with the arrow key before moving past it', async () => {
    await selectInlineWpWithKeyboard();

    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Work package #123, Bug, In Progress, Fix login bug. Press Enter to open its options.');

    await userEvent.keyboard('{ArrowLeft}x');
    expect(firstParagraphText()).toMatch(/^before x#123/);
  });

  it('announces an inline WP selected while it was still loading once it has loaded', async () => {
    let respond = () => {};
    const responded = new Promise<void>((resolve) => { respond = resolve; });
    worker.use(http.get('http://localhost:3000/api/v3/work_packages', async () => {
      await responded;
      return workPackageCollection([mockWorkPackage]);
    }));
    onTestFinished(() => worker.resetHandlers());

    let editor:any;
    renderEditor({ initialContent: inlineWpDocument, onEditor: (created) => { editor = created; } });
    await expect.element(page.getByText('#123…')).toBeVisible();

    putCaretBehindInlineWp(editor);
    await userEvent.keyboard('{ArrowLeft}');
    respond();

    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Work package #123, Bug, In Progress, Fix login bug. Press Enter to open its options.');
  });

  it('announces only what a compact inline WP shows', async () => {
    await selectInlineWpWithKeyboard(inlineWpDocumentOfSize('xs'));

    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Work package #123, Bug, Fix login bug. Press Enter to open its options.');
  });

  it('announces what the hover preview of a tiny inline WP shows', async () => {
    await selectInlineWpWithKeyboard(inlineWpDocumentOfSize('xxs'));

    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Work package #123, Bug, In Progress, Fix login bug. Press Enter to open its options.');
  });

  it('spells out the dash of a semantic identifier, while its menu button keeps the shown name', async () => {
    let editor:any;
    renderEditor({
      initialContent: [{
        type: 'paragraph',
        content: ['before ', { type: 'openProjectWorkPackageInline', props: { wpid: '789', size: 's', displayId: 'DWPS-1' } }],
      }],
      onEditor: (created) => { editor = created; },
    });
    await expect.element(page.getByRole('button', { name: 'Work package DWPS-1' })).toBeVisible();

    putCaretBehindInlineWp(editor);
    await userEvent.keyboard('{ArrowLeft}');

    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Work package DWPS dash 1, Feature, Open, Semantic ID work package. Press Enter to open its options.');
  });

  it('keeps the formatting toolbar closed while the inline WP is selected', async () => {
    await selectInlineWpWithKeyboard();
    await expect.poll(() => liveRegion()?.textContent).not.toBe('');

    expect(formattingToolbarVisible()).toBe(false);
  });

  it('selects the inline WP coming from the other side as well', async () => {
    await renderInlineWpWithCaretBehindIt();
    await userEvent.keyboard('{ArrowLeft}{ArrowLeft}{ArrowRight}');

    await userEvent.keyboard('{Enter}');

    await expect.element(optionsMenu()).toBeVisible();
  });
});

describe('Work package keyboard access - the options menu of an inline WP', () => {
  it('opens on Enter and takes the focus onto its first item', async () => {
    await selectInlineWpWithKeyboard();

    await userEvent.keyboard('{Enter}');

    await expect.element(optionsMenu()).toBeVisible();
    await expect.element(openItem()).toHaveFocus();
    expect(firstParagraphText()).toMatch(/^before #123/);
    await expect.element(page.getByText(NEXT_LINE)).toBeVisible();
  });

  it('opens on Space without replacing the inline WP', async () => {
    await selectInlineWpWithKeyboard();

    await userEvent.keyboard(' ');

    await expect.element(openItem()).toHaveFocus();
    expect(firstParagraphText()).toMatch(/^before #123/);
  });

  it('moves between its items with the arrow keys, Home and End', async () => {
    await selectInlineWpWithKeyboard();
    await userEvent.keyboard('{Enter}');
    await expect.element(openItem()).toHaveFocus();

    await userEvent.keyboard('{ArrowRight}');
    await expect.element(sizeItem()).toHaveFocus();

    await userEvent.keyboard('{End}');
    await expect.element(removeItem()).toHaveFocus();

    await userEvent.keyboard('{ArrowRight}');
    await expect.element(openItem()).toHaveFocus();

    await userEvent.keyboard('{ArrowLeft}');
    await expect.element(removeItem()).toHaveFocus();

    await userEvent.keyboard('{Home}');
    await expect.element(openItem()).toHaveFocus();
  });

  it('closes on Escape and hands the focus back to the editor with the inline WP still selected', async () => {
    await selectInlineWpWithKeyboard();
    await userEvent.keyboard('{Enter}');
    await expect.element(openItem()).toHaveFocus();

    await userEvent.keyboard('{Escape}');

    await expect.element(optionsMenu()).not.toBeInTheDocument();
    await expect.element(page.getByRole('textbox')).toHaveFocus();

    await userEvent.keyboard('{Enter}');
    await expect.element(openItem()).toHaveFocus();
  });

  it('closes on Tab and hands the focus back to the editor', async () => {
    await selectInlineWpWithKeyboard();
    await userEvent.keyboard('{Enter}');
    await expect.element(openItem()).toHaveFocus();

    await userEvent.keyboard('{Tab}');

    await expect.element(optionsMenu()).not.toBeInTheDocument();
    await expect.element(page.getByRole('textbox')).toHaveFocus();
  });

  it('changes the size from the keyboard', async () => {
    await openOptionsWithKeyboard();
    await userEvent.keyboard('{ArrowRight}');
    await expect.element(sizeItem()).toHaveAccessibleName('Change size: Regular');

    await userEvent.keyboard('{Enter}');
    const regular = page.getByRole('menuitemradio', { name: 'Regular' });
    await expect.element(regular).toHaveFocus();
    await expect.element(regular).toHaveAttribute('aria-checked', 'true');

    await userEvent.keyboard('{ArrowUp}{Enter}');

    await expect.element(optionsMenu()).not.toBeInTheDocument();
    await expect.element(page.getByText('In Progress', { exact: true })).not.toBeInTheDocument();
    await expect.element(page.getByText('Fix login bug')).toBeVisible();
    await expect.element(page.getByRole('textbox')).toHaveFocus();
  });

  it('opens the size menu with the up and down arrow keys as well', async () => {
    await openOptionsWithKeyboard();
    await userEvent.keyboard('{ArrowRight}{ArrowDown}');

    const regular = page.getByRole('menuitemradio', { name: 'Regular' });
    await expect.element(regular).toHaveFocus();
    await expect.element(sizeItem()).toHaveAttribute('aria-expanded', 'true');

    await userEvent.keyboard('{Escape}{ArrowUp}');
    await expect.element(regular).toHaveFocus();
  });

  it('opens its options rather than the preview of a tiny inline WP', async () => {
    await selectInlineWpWithKeyboard(inlineWpDocumentOfSize('xxs'));

    await userEvent.keyboard('{Enter}');

    await expect.element(openItem()).toHaveFocus();
    await expect.element(page.getByTestId('wp-preview')).not.toBeInTheDocument();
  });

  it('closes only the size menu on Escape and puts the focus back on the item that opened it', async () => {
    await openOptionsWithKeyboard();
    await userEvent.keyboard('{ArrowRight}{Enter}');
    await expect.element(page.getByRole('menuitemradio', { name: 'Regular' })).toHaveFocus();

    await userEvent.keyboard('{Escape}');

    await expect.element(page.getByTestId('size-menu')).not.toBeInTheDocument();
    await expect.element(sizeItem()).toHaveFocus();
    await expect.element(sizeItem()).toHaveAttribute('aria-expanded', 'false');
  });

  it('removes the inline WP from the keyboard and hands the focus back to the editor', async () => {
    await openOptionsWithKeyboard();
    await userEvent.keyboard('{End}{Enter}');

    await expect.element(page.getByText('#123', { exact: true })).not.toBeInTheDocument();
    await expect.element(page.getByRole('textbox')).toHaveFocus();
    expect(liveRegion()?.textContent).toBe('');
  });

  it('leaves the focus in the editor when a pointer opened it, and keeps it there on Escape', async () => {
    renderEditor({ initialContent: inlineWpDocument });
    await openInlineWorkPackagePopover();

    await expect.element(page.getByRole('textbox')).toHaveFocus();

    await userEvent.keyboard('{Escape}');
    await expect.element(optionsMenu()).not.toBeInTheDocument();
    await expect.element(page.getByRole('textbox')).toHaveFocus();
  });

  it('only closes on Tab when a pointer opened it, instead of moving the focus on', async () => {
    renderEditor({ initialContent: inlineWpDocument });
    await openInlineWorkPackagePopover();

    await userEvent.keyboard('{Tab}');

    await expect.element(optionsMenu()).not.toBeInTheDocument();
    await expect.element(page.getByRole('textbox')).toHaveFocus();
  });

  it('draws its own focus ring on the item in focus, whatever the host page does to focused buttons', async () => {
    const hostStyles = document.createElement('style');
    hostStyles.textContent = `
      :focus-visible { outline: none !important; }
      button:focus-visible { box-shadow: none; }
    `;
    document.head.appendChild(hostStyles);
    onTestFinished(() => hostStyles.remove());

    await selectInlineWpWithKeyboard();
    await userEvent.keyboard('{Enter}');
    await expect.element(openItem()).toHaveFocus();
    expect(getComputedStyle(openItem().element()).boxShadow).toBe('rgb(100, 160, 255) 0px 0px 0px 2px inset');

    await userEvent.keyboard('{ArrowRight}{Enter}');
    const regular = page.getByRole('menuitemradio', { name: 'Regular' });
    await expect.element(regular).toHaveFocus();
    expect(getComputedStyle(regular.element()).boxShadow).toBe('rgb(100, 160, 255) 0px 0px 0px 2px inset');
  });

  it('works inside a shadow root', async () => {
    let editor:any;
    const { shadowRoot } = await renderEditorInShadowDom({
      initialContent: inlineWpDocument,
      onEditor: (created) => { editor = created; },
    });
    await waitForLoadedInlineWp();
    // toHaveFocus compares against document.activeElement, which is only the shadow host.
    const focused = () => shadowRoot.activeElement;

    putCaretBehindInlineWp(editor);
    await userEvent.keyboard('{ArrowLeft}{Enter}');

    await expect.poll(focused).toBe(openItem().element());

    await userEvent.keyboard('{Escape}');
    await expect.poll(focused).toBe(page.getByRole('textbox').element());
  });
});

describe('Work package keyboard access - what a screen reader is told about an inline WP', () => {
  it('exposes the identifier as the button that opens the options, next to the subject link', async () => {
    renderEditor({ initialContent: inlineWpDocument });
    const menuButton = page.getByRole('button', { name: 'Work package #123' });
    await expect.element(menuButton).toBeVisible();

    await expect.element(menuButton).toHaveAttribute('aria-haspopup', 'menu');
    await expect.element(menuButton).toHaveAttribute('aria-expanded', 'false');

    const subject = page.getByRole('link', { name: 'Fix login bug' });
    await expect.element(subject).toBeVisible();
    expect(subject.element().closest('[role="button"]')).toBeNull();

    await openInlineWorkPackagePopover();
    await expect.element(menuButton).toHaveAttribute('aria-expanded', 'true');
  });
});

describe('Work package keyboard access - a block card', () => {
  it('is selected with the arrow key and opens its options on Enter', async () => {
    renderEditor({ initialContent: blockDocument });
    await expect.element(page.getByTestId('block-card')).toBeVisible();

    await userEvent.click(page.getByText('above'));
    await userEvent.keyboard('{End}{ArrowDown}');

    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Work package #123, Bug, In Progress, Fix login bug. Press Enter to open its options.');
    expect(formattingToolbarVisible()).toBe(false);

    await userEvent.keyboard('{Enter}');

    await expect.element(openItem()).toHaveFocus();
    await expect.element(page.getByTestId('block-card')).toBeVisible();

    await userEvent.keyboard('{Escape}');
    await expect.element(page.getByRole('textbox')).toHaveFocus();
  });

  it('announces the next card when the selection moves straight from one card to another', async () => {
    let editor:any;
    renderEditor({
      onEditor: (created) => { editor = created; },
      initialContent: [
        { type: 'openProjectWorkPackageBlock', props: { wpid: 123, size: 'm', displayId: '123' } },
        { type: 'openProjectWorkPackageBlock', props: { wpid: 456, size: 'm', displayId: '456' } },
        { type: 'paragraph', content: 'below' },
      ],
    });
    await expect.element(page.getByText('Add dark mode')).toBeVisible();

    await userEvent.click(page.getByText('below'));
    await userEvent.keyboard('{Home}{ArrowUp}');
    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Work package #456, Feature, Open, Add dark mode. Press Enter to open its options.');

    // In one transaction, so the card gaining the selection hears of it first.
    selectBlockNode(editor, editor.document[0].id);
    await expect.poll(() => liveRegion()?.textContent)
      .toBe('Work package #123, Bug, In Progress, Fix login bug. Press Enter to open its options.');
  });

  it('only closes on Tab when a pointer opened it, instead of nesting the block', async () => {
    let editor:any;
    renderEditor({ initialContent: blockDocument, onEditor: (created) => { editor = created; } });
    await openBlockCardPopover();

    await userEvent.keyboard('{Tab}');

    await expect.element(optionsMenu()).not.toBeInTheDocument();
    await expect.element(page.getByRole('textbox')).toHaveFocus();
    expect(editor.document.map((block:{ type:string }) => block.type)).toContain('openProjectWorkPackageBlock');
  });

  it('exposes the identifier as the button that opens the options, next to the subject link', async () => {
    renderEditor({ initialContent: blockDocument });
    const card = page.getByTestId('block-card');
    await expect.element(card).toBeVisible();

    expect(card.element().getAttribute('role')).toBeNull();

    const menuButton = card.getByRole('button', { name: 'Work package #123' });
    await expect.element(menuButton).toHaveAttribute('aria-haspopup', 'menu');

    const subject = card.getByRole('link', { name: 'Fix login bug' });
    expect(subject.element().closest('[role="button"]')).toBeNull();
  });
});
