import { afterEach, beforeEach, describe, expect, it, onTestFinished, vi } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { http, HttpResponse } from 'msw';
import { renderEditor } from '../../../helpers/renderEditor';
import {
  attributeField,
  attributePreview,
  attributePropsIn,
  insertAttributeButton,
  pickAttribute,
  type EditorDocument,
} from '../../../helpers/attributeHelpers';
import { openProjectAttributeDialog } from '../../../helpers/editorHelpers';
import { worker } from '../../../mocks/browser';

let editor:EditorDocument;

const attributeProps = () => attributePropsIn(editor, 'openProjectProjectAttributeInline');

const dialog = () => page.getByRole('dialog', { name: 'Insert project attribute' });
const projectField = () => page.getByRole('combobox', { name: 'Project' });

async function pickProject(term:string, name:string) {
  await userEvent.click(projectField());
  await userEvent.keyboard(term);
  await userEvent.click(page.getByRole('treeitem', { name }));
}

// Pressed until the editor has caught up with the selection the browser made.
async function copyUntilHolding(text:string):Promise<DataTransfer> {
  let copied:Record<string, string> = {};
  const onCopy = ({ clipboardData }:ClipboardEvent) => {
    copied = Object.fromEntries((clipboardData?.types ?? []).map((type) => [type, clipboardData!.getData(type)]));
  };
  window.addEventListener('copy', onCopy);
  onTestFinished(() => window.removeEventListener('copy', onCopy));

  await vi.waitFor(async () => {
    await userEvent.keyboard('{Control>}c{/Control}');
    expect(copied['text/plain'] ?? '').toContain(text);
  });

  const data = new DataTransfer();
  Object.entries(copied).forEach(([type, content]) => data.setData(type, content));
  return data;
}

function paste(clipboardData:DataTransfer) {
  page.getByRole('textbox').element().dispatchEvent(
    new ClipboardEvent('paste', { clipboardData, bubbles: true, cancelable: true }),
  );
}

async function insertAttribute(name:string) {
  await openProjectAttributeDialog();
  await pickProject('Apollo', 'Apollo program');
  await pickAttribute(name);
  await userEvent.click(insertAttributeButton());
  await expect.element(dialog()).not.toBeInTheDocument();
}

beforeEach(() => {
  renderEditor({ onEditor: (instance) => { editor = instance; } });
});

afterEach(() => {
  worker.resetHandlers();
});

describe('Insert project attribute', () => {
  it('starts in the project field and offers attributes only once a project is chosen', async () => {
    await openProjectAttributeDialog();

    await vi.waitFor(() => expect(document.activeElement).toBe(projectField().element()));
    await expect.element(page.getByPlaceholder('Select a project first')).toBeDisabled();
    await expect.element(attributePreview()).toHaveTextContent('Choose a project and an attribute');
    await expect.element(insertAttributeButton()).toBeDisabled();
    await expect.element(page.getByRole('radio', { name: 'Value', exact: true })).toBeChecked();
  });

  it('previews and inserts the chosen attribute', async () => {
    await openProjectAttributeDialog();
    await pickProject('Apollo', 'Apollo program');
    await pickAttribute('Status');
    await userEvent.click(page.getByRole('radio', { name: 'Label + value' }));
    await expect.element(attributePreview()).toHaveTextContent('Status: On track');

    await userEvent.click(insertAttributeButton());

    await expect.element(dialog()).not.toBeInTheDocument();
    expect(attributeProps()).toEqual([{ projectId: '11', identifier: 'apollo', attribute: 'status', display: 'both' }]);
    await expect.element(page.getByRole('textbox')).toHaveTextContent('Status: On track');
  });

  it('references a custom field by its name', async () => {
    await insertAttribute('Budget owner');

    expect(attributeProps()).toMatchObject([{ attribute: 'Budget owner', display: 'value' }]);
    await expect.element(page.getByRole('textbox')).toHaveTextContent('Mira Hofmann');
  });

  it('finds a project by its id', async () => {
    await openProjectAttributeDialog();
    await pickProject('12', 'Gemini');

    await expect.element(projectField()).toHaveValue('Gemini');
  });

  it('offers the attributes of the chosen project alone', async () => {
    const offered = () => page.getByRole('option').elements().map((option) => option.textContent);

    await openProjectAttributeDialog();
    await pickProject('Apollo', 'Apollo program');
    await userEvent.click(attributeField());
    await expect.poll(offered).toEqual(['Active', 'Budget', 'Budget owner', 'Description', 'Identifier', 'Name', 'Public', 'Status']);
    await userEvent.keyboard('{Escape}');

    await pickProject('Gemini', 'Gemini');
    await userEvent.click(attributeField());
    await expect.poll(offered).toEqual(['Active', 'Identifier', 'Name', 'Public', 'Region', 'Status']);
  });

  it('says so when another project lacks the chosen attribute', async () => {
    await openProjectAttributeDialog();
    await pickProject('Apollo', 'Apollo program');
    await pickAttribute('Budget');
    await pickProject('Gemini', 'Gemini');

    await expect.element(page.getByRole('status').getByText('"Budget" is not available on gemini.')).toBeVisible();
    await expect.element(insertAttributeButton()).toBeDisabled();
  });

  it('says so when the attributes cannot be loaded, and loads them again on request', async () => {
    worker.use(http.get('http://localhost:3000/api/v3/workspaces/schema', () =>
      HttpResponse.json({}, { status: 500 }), { once: true }));

    await openProjectAttributeDialog();
    await pickProject('Apollo', 'Apollo program');
    await expect.element(page.getByRole('alert')).toHaveTextContent('The attributes of apollo could not be loaded. Try again');

    await userEvent.click(page.getByRole('button', { name: 'Try again' }));
    await pickAttribute('Status');
    await expect.element(attributePreview()).toHaveTextContent('On track');
  });

  it('prefills the next invocation with the previous choice', async () => {
    await insertAttribute('Budget');

    await openProjectAttributeDialog();

    await expect.element(page.getByText('Prefilled with your last selection')).toBeVisible();
    await expect.element(projectField()).toHaveValue('Apollo program');
    await expect.element(attributePreview()).toHaveTextContent('12.5');
  });

  it('leaves nothing behind on Escape or a click outside while nothing is chosen', async () => {
    await openProjectAttributeDialog();
    await userEvent.keyboard('{Escape}');
    await expect.element(dialog()).not.toBeInTheDocument();
    expect(attributeProps()).toEqual([]);

    await openProjectAttributeDialog();
    await userEvent.click(document.elementFromPoint(5, 5)!, { position: { x: 5, y: 5 } });
    await expect.element(dialog()).not.toBeInTheDocument();
    expect(attributeProps()).toEqual([]);
  });

  it('keeps a filled form on Escape', async () => {
    await openProjectAttributeDialog();
    await pickProject('Apollo', 'Apollo program');
    await userEvent.keyboard('{Escape}');

    await expect.element(dialog()).toBeVisible();
  });

  it('opens the project from the menu of an inserted attribute', async () => {
    const open = vi.spyOn(window, 'open').mockReturnValue(null);
    onTestFinished(() => open.mockRestore());
    await insertAttribute('Status');

    await userEvent.click(page.getByRole('textbox').getByText('On track'));
    await userEvent.click(page.getByRole('menuitem', { name: 'Open project apollo in new tab' }));

    expect(open).toHaveBeenCalledWith('http://localhost:3000/projects/apollo', '_blank', 'noopener,noreferrer');
  });

  it('is copied along with the text around it, and pasted as the same attribute', async () => {
    await insertAttribute('Status');
    await userEvent.keyboard('after{Shift>}{Home}{/Shift}');
    const [inserted] = attributeProps();

    const copied = await copyUntilHolding('projectValue:apollo:"status" after');
    await userEvent.keyboard('{End}');
    paste(copied);

    await vi.waitFor(() => expect(attributeProps()).toEqual([inserted, inserted]));
  });

  it('opens its options on Enter once clicked, instead of giving way to a line break', async () => {
    await insertAttribute('Status');
    const inserted = attributeProps();

    await userEvent.click(page.getByRole('textbox').getByText('On track'));
    await userEvent.keyboard('{Enter}');

    await expect.element(page.getByRole('menuitem', { name: 'Open project apollo in new tab' })).toHaveFocus();
    expect(attributeProps()).toEqual(inserted);
  });

  it('is not taken for the subject of a new work package', async () => {
    await insertAttribute('Status');
    await userEvent.keyboard('after{Shift>}{Home}{/Shift}');

    await expect.element(page.getByRole('toolbar')).toBeVisible();
    await expect.element(page.getByRole('button', { name: 'Create work package' })).not.toBeInTheDocument();
  });

  describe('with a long text', () => {
    const blocks = () => editor.document
      .filter(({ type }) => type === 'openProjectProjectAttributeBlock')
      .map(({ props }) => props);
    const description = { projectId: '11', identifier: 'apollo', attribute: 'description', display: 'value' };

    it('previews and inserts it as a block', async () => {
      await openProjectAttributeDialog();
      await pickProject('Apollo', 'Apollo program');
      await pickAttribute('Description');
      await expect.element(attributePreview().getByText('To the moon')).toHaveProperty('tagName', 'P');

      await userEvent.click(insertAttributeButton());

      await expect.element(dialog()).not.toBeInTheDocument();
      expect(blocks()).toEqual([description]);
      expect(attributeProps()).toEqual([]);
      await expect.element(page.getByText('To the moon')).toBeVisible();
    });

    it('changes what it shows and is removed from its menu', async () => {
      await insertAttribute('Description');

      await userEvent.click(page.getByText('To the moon'));
      await userEvent.click(page.getByRole('menuitem', { name: 'Change what is shown: Value' }));
      await userEvent.click(page.getByRole('menuitemradio', { name: 'Label + value' }));
      await vi.waitFor(() => expect(blocks()).toEqual([{ ...description, display: 'both' }]));
      await expect.element(page.getByText('Description', { exact: true })).toBeVisible();

      await userEvent.click(page.getByText('To the moon'));
      await userEvent.click(page.getByRole('menuitem', { name: 'Remove project attribute' }));
      await vi.waitFor(() => expect(blocks()).toEqual([]));
    });

    it('is copied once clicked, and pasted as the same block', async () => {
      await insertAttribute('Description');
      await userEvent.click(page.getByText('To the moon'));
      await userEvent.keyboard('{Escape}');

      const copied = await copyUntilHolding('projectValue:apollo:"description"');
      await userEvent.keyboard('{ArrowDown}');
      paste(copied);

      await vi.waitFor(() => expect(blocks()).toEqual([description, description]));
    });
  });
});
