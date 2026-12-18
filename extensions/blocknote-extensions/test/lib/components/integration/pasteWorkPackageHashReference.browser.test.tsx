import { describe, it, expect, afterEach } from 'vitest';
import { http, HttpResponse } from 'msw';
import { page, userEvent } from 'vitest/browser';
import { renderEditor } from '../../../helpers/renderEditor';
import { pastePlainText } from '../../../helpers/editorHelpers';
import { worker } from '../../../mocks/browser';

interface Node { type:string, text?:string, props?:Record<string, unknown>, content?:Node[] }
interface Editor { document:Node[] }

async function renderEmptyEditor() {
  let editor:Editor | undefined;
  renderEditor({ onEditor: (instance) => { editor = instance; } });
  await userEvent.click(page.getByRole('textbox'));
  return () => editor!;
}

function inlineContent(editor:Editor):Node[] {
  return editor.document.flatMap((block) => block.content ?? []);
}

function inlineWorkPackages(editor:Editor) {
  return inlineContent(editor)
    .filter((node) => node.type === 'openProjectWorkPackageInline')
    .map((node) => node.props);
}

function text(editor:Editor):string {
  return inlineContent(editor).map((node) => node.text ?? '').join('');
}

describe('Paste work package hash reference', () => {
  afterEach(() => worker.resetHandlers());

  it.each([
    ['#', 'xxs'],
    ['##', 'xs'],
    ['###', 's'],
  ])('creates an inline WP of the size %s asks for, not a block WP', async (hashes, size) => {
    const editor = await renderEmptyEditor();

    pastePlainText(`${hashes}123`);

    await expect.poll(() => inlineWorkPackages(editor())).toEqual([{ wpid: '123', size, displayId: '123' }]);
    expect(document.querySelector('[data-testid="block-card"]')).toBeNull();
  });

  it('creates a block WP from four hashes', async () => {
    await renderEmptyEditor();

    pastePlainText('####123');

    await expect.element(page.getByTestId('block-card')).toBeVisible();
    await expect.element(page.getByText('Fix login bug')).toBeVisible();
  });

  it('creates inline WPs for semantic identifiers and keeps the surrounding text', async () => {
    const editor = await renderEmptyEditor();

    pastePlainText('See #DWPS-1 and ##456.');

    await expect.poll(() => inlineWorkPackages(editor())).toEqual([
      { wpid: '789', size: 'xxs', displayId: 'DWPS-1' },
      { wpid: '456', size: 'xs', displayId: '456' },
    ]);
    expect(text(editor())).toBe('See  and .');
  });

  it('creates a single inline WP from a markdown link labeled with its reference', async () => {
    const editor = await renderEmptyEditor();

    pastePlainText('[#DWPS-1](<http://localhost:3000/wp/DWPS-1>) done');

    await expect.poll(() => inlineWorkPackages(editor())).toEqual([{ wpid: '789', size: 's', displayId: 'DWPS-1' }]);
    expect(text(editor())).toBe(' done');
  });

  it('keeps the reference as text when the work package cannot be reached', async () => {
    worker.use(
      http.get('http://localhost:3000/api/v3/work_packages/GONE-1', () =>
        HttpResponse.json({ message: 'not found' }, { status: 404 })
      )
    );
    const editor = await renderEmptyEditor();

    pastePlainText('See #GONE-1 and #123');

    await expect.poll(() => inlineWorkPackages(editor())).toHaveLength(1);
    expect(text(editor())).toBe('See #GONE-1 and  ');
    expect(document.querySelector('[contenteditable] a')).toBeNull();
  });

  it('keeps references in a code block as text', async () => {
    const editor = await renderEmptyEditor();

    pastePlainText('```css\ncolor: #333;\n```');

    await expect.element(page.getByText('color: #333;')).toBeVisible();
    expect(inlineWorkPackages(editor())).toEqual([]);
  });

  it('keeps references in inline code as text', async () => {
    const editor = await renderEmptyEditor();

    pastePlainText('Run `#123` now');

    await expect.element(page.getByText('#123')).toBeVisible();
    expect(inlineWorkPackages(editor())).toEqual([]);
  });
});
