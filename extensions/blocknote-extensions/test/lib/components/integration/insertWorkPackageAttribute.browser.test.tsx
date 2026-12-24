import { describe, it, expect, vi, afterEach, beforeEach } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { http, HttpResponse } from 'msw';
import { cleanup } from 'vitest-browser-react';
import { BlockNoteSchema } from '@blocknote/core';
import { renderEditor } from '../../../helpers/renderEditor';
import { openProjectWorkPackageAttributeInlineSpec } from '../../../../lib';
import { attributePreview, attributePropsIn, insertAttributeButton, pickAttribute, type EditorDocument } from '../../../helpers/attributeHelpers';
import { openEditorAndType, openWorkPackageAttributeDialog, SEARCH_PLACEHOLDER } from '../../../helpers/editorHelpers';
import { worker } from '../../../mocks/browser';
import { requestedWorkPackageIds } from '../../../mocks/handlers';
import { mockAttributeWorkPackage, mockMilestoneWorkPackage, mockSpentUnits, SPENT_UNITS_HREF } from '../../../mocks/workPackageAttributes';
import { loadServerErrorWorkPackages, requestsDuring } from '../../../helpers/requestHelpers';
import { recordFrames, untilStill } from '../../../helpers/animationHelpers';

let editor:EditorDocument & {
  insertBlocks:(blocks:unknown[], reference:unknown, placement:'before' | 'after') => void,
};

const attributeProps = () => attributePropsIn(editor, 'openProjectWorkPackageAttributeInline');

const dialog = () => page.getByRole('dialog', { name: 'Insert work package attribute' });

const workPackageField = () => page.getByRole('combobox', { name: 'Work package' });
const selectedWorkPackage = () => page.getByTestId('op-bn-wp-attribute-work-package-selected');

function answerSearchWith(elements:object[]) {
  worker.use(
    http.get('http://localhost:3000/api/v3/work_packages', ({ request }) =>
      (requestedWorkPackageIds(request) ? undefined : HttpResponse.json({ _embedded: { elements } })))
  );
}

const workPackageWith = (type:string, subject:string) => ({
  ...mockAttributeWorkPackage,
  subject,
  _links: { ...mockAttributeWorkPackage._links, type: { ...mockAttributeWorkPackage._links.type, title: type } },
});

async function pickWorkPackage(term:string, subject:string) {
  await userEvent.fill(workPackageField(), term);
  await userEvent.click(page.getByRole('option', { name: new RegExp(subject) }));
}

beforeEach(() => {
  answerSearchWith([mockAttributeWorkPackage, mockMilestoneWorkPackage]);
  renderEditor({ onEditor: (instance) => { editor = instance; } });
});

afterEach(() => {
  worker.resetHandlers();
});

describe('Insert work package attribute', () => {
  it('starts in the work package field', async () => {
    await openWorkPackageAttributeDialog();
    await expect.element(page.getByRole('option', { name: /Work package attribute/ })).not.toBeInTheDocument();
    expect(getComputedStyle(workPackageField().element(), '::placeholder').opacity).toBe('1');

    await vi.waitFor(() => expect(document.activeElement).toBe(workPackageField().element()));
    await userEvent.keyboard('Redesign');
    await expect.element(page.getByRole('option', { name: /Redesign onboarding flow/ })).toBeVisible();
  });

  it('offers attributes only once a work package is chosen', async () => {
    await openWorkPackageAttributeDialog();

    await expect.element(page.getByPlaceholder('Select a work package first')).toBeDisabled();
    const attributeStyle = getComputedStyle(page.getByPlaceholder('Select a work package first').element());
    expect(attributeStyle.cursor).toBe('not-allowed');
    expect(attributeStyle.backgroundColor).not.toBe(getComputedStyle(workPackageField().element()).backgroundColor);
    await expect.element(attributePreview()).toHaveTextContent('Choose a work package and an attribute');
    await expect.element(insertAttributeButton()).toBeDisabled();
    expect(getComputedStyle(insertAttributeButton().element()).backgroundColor).toBe('rgb(149, 216, 166)');
  });

  it('centers what the preview shows vertically', async () => {
    const expectCentered = (content:Element) => {
      const box = attributePreview().element().getBoundingClientRect();
      const { top, bottom } = content.getBoundingClientRect();
      expect(Math.abs((top - box.top) - (box.bottom - bottom))).toBeLessThanOrEqual(1);
    };

    await openWorkPackageAttributeDialog();
    expectCentered(attributePreview().getByText('Choose a work package and an attribute').element());

    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Status');
    await expect.element(attributePreview()).toHaveTextContent('In progress');
    expectCentered(attributePreview().element().querySelector('.op-bn-wp-attribute')!);
  });

  it('draws its preview with the colors of the editor it was opened from', async () => {
    await openWorkPackageAttributeDialog();
    const editorStyle = getComputedStyle(document.querySelector('.bn-container')!);
    const dialogStyle = getComputedStyle(dialog().element());

    for (const name of ['--bn-colors-editor-background', '--bn-colors-editor-text']) {
      expect(editorStyle.getPropertyValue(name)).not.toBe('');
      expect(dialogStyle.getPropertyValue(name)).toBe(editorStyle.getPropertyValue(name));
    }
  });

  it('marks a single result when the keys move on from the hovered one', async () => {
    await openWorkPackageAttributeDialog();
    await userEvent.type(page.getByPlaceholder(SEARCH_PLACEHOLDER), 'e');
    await userEvent.hover(page.getByRole('option', { name: /Redesign onboarding flow/ }));
    await userEvent.keyboard('{ArrowDown}');

    const marked = Array.from(document.querySelectorAll('[role="option"]'))
      .filter((option) => getComputedStyle(option).backgroundColor !== 'rgba(0, 0, 0, 0)');
    expect(marked.map((option) => option.textContent)).toEqual([expect.stringContaining('Public beta')]);
  });

  it('sets the id of a result in grey and its type smaller than the subject', async () => {
    await openWorkPackageAttributeDialog();
    await userEvent.type(page.getByPlaceholder(SEARCH_PLACEHOLDER), 'Redesign');
    await expect.element(page.getByRole('option', { name: /Redesign onboarding flow/ })).toBeVisible();

    const option = page.getByRole('option', { name: /Redesign onboarding flow/ }).element();
    const style = (selector:string) => getComputedStyle(option.querySelector(selector)!);
    const subject = getComputedStyle(page.getByRole('option').getByText('Redesign onboarding flow').element());

    expect(style('.op-bn-work-package--id').color).not.toBe(subject.color);
    expect(style('.op-bn-work-package--id').fontSize).toBe(subject.fontSize);
    expect(parseFloat(style('.op-bn-work-package--type').fontSize)).toBeLessThan(parseFloat(subject.fontSize));
  });

  it('sets the id, type and subject of a result on one baseline', async () => {
    await openWorkPackageAttributeDialog();
    await userEvent.type(page.getByPlaceholder(SEARCH_PLACEHOLDER), 'Redesign');
    await expect.element(page.getByRole('option', { name: /Redesign onboarding flow/ })).toBeVisible();

    const option = page.getByRole('option', { name: /Redesign onboarding flow/ }).element();
    // An empty inline-block sits with its bottom on the baseline of the text around it.
    const baselineOf = (element:Element) => {
      const probe = document.createElement('span');
      probe.style.display = 'inline-block';
      element.append(probe);
      const { bottom } = probe.getBoundingClientRect();
      probe.remove();
      return bottom;
    };
    const subject = baselineOf(page.getByRole('option').getByText('Redesign onboarding flow').element());

    expect(baselineOf(option.querySelector('.op-bn-work-package--id')!)).toBeCloseTo(subject, 0);
    expect(baselineOf(option.querySelector('.op-bn-work-package--type')!)).toBeCloseTo(subject, 0);
  });

  it('keeps the reference of a result with a long subject on one line', async () => {
    answerSearchWith([{ ...mockAttributeWorkPackage, subject: 'Test'.repeat(40) }]);
    await openWorkPackageAttributeDialog();
    await userEvent.type(page.getByPlaceholder(SEARCH_PLACEHOLDER), 'Test');
    await expect.element(page.getByRole('option').getByText('Feature')).toBeVisible();

    const type = page.getByRole('option').getByText('Feature').element();
    expect(type.getBoundingClientRect().width).toBeGreaterThan(type.getBoundingClientRect().height);
  });

  it('shows the whole subject of a result on hover', async () => {
    const subject = 'Test'.repeat(40);
    answerSearchWith([{ ...mockAttributeWorkPackage, subject }]);
    await openWorkPackageAttributeDialog();
    await userEvent.type(page.getByPlaceholder(SEARCH_PLACEHOLDER), 'Test');

    await expect.element(page.getByRole('option').getByText(subject)).toHaveAttribute('title', subject);
  });

  it('shows the whole reference of the chosen work package on hover', async () => {
    const subject = 'Test'.repeat(40);
    answerSearchWith([{ ...mockAttributeWorkPackage, subject }]);
    await openWorkPackageAttributeDialog();
    await expect.element(workPackageField()).not.toHaveAttribute('title');

    await pickWorkPackage('Test', subject);
    await expect.element(workPackageField()).toHaveAttribute('title', `PROJ-321 · Feature · ${subject}`);

    await userEvent.keyboard('{Backspace}');
    await expect.element(workPackageField()).not.toHaveAttribute('title');
  });

  describe.each([
    { fit: 'a short type', type: 'Feature', subject: 'Redesign onboarding flow' },
    { fit: 'a type wider than 40% next to a short subject', type: 'Long'.repeat(7), subject: 'Fix' },
  ])('with $fit', ({ type, subject }) => {
    const clippedIn = (row:ReturnType<typeof page.getByRole>) => [type, subject].filter((text) => {
      const element = row.getByText(text, { exact: true }).element();
      return element.scrollWidth > element.clientWidth;
    });

    beforeEach(() => {
      answerSearchWith([workPackageWith(type, subject)]);
    });

    it('shows the whole type and subject of the chosen work package', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage(subject, subject);

      expect(clippedIn(selectedWorkPackage())).toEqual([]);
    });

    it('shows the whole type and subject of a result', async () => {
      await openWorkPackageAttributeDialog();
      await userEvent.type(page.getByPlaceholder(SEARCH_PLACEHOLDER), subject);
      const option = page.getByRole('option', { name: new RegExp(subject) });
      await expect.element(option).toBeVisible();

      expect(clippedIn(option)).toEqual([]);
    });
  });

  describe('with a long type', () => {
    const type = 'Very'.repeat(30);
    const subject = 'Test'.repeat(40);
    const widthOf = (element:Element) => element.getBoundingClientRect().width;

    beforeEach(() => {
      answerSearchWith([workPackageWith(type, subject)]);
    });

    it('keeps a result within the list, leaving room for its subject', async () => {
      await openWorkPackageAttributeDialog();
      await userEvent.type(page.getByPlaceholder(SEARCH_PLACEHOLDER), 'Test');
      const typeLabel = page.getByRole('option').getByText(type);
      await expect.element(typeLabel).toHaveAttribute('title', type);

      const list = page.getByTestId('op-bn-wp-attribute-work-package-list-popover').element();
      expect(list.scrollWidth).toBeLessThanOrEqual(list.clientWidth);
      expect(widthOf(typeLabel.element())).toBeGreaterThan(typeLabel.element().getBoundingClientRect().height);
      expect(widthOf(page.getByRole('option').getByText(subject).element())).toBeGreaterThan(widthOf(typeLabel.element()));
    });

    it('keeps the chosen work package within the field, leaving room for its subject', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Test', subject);

      const layer = selectedWorkPackage().element();
      expect(layer.scrollWidth).toBeLessThanOrEqual(layer.clientWidth);
      expect(widthOf(selectedWorkPackage().getByText(subject).element()))
        .toBeGreaterThan(widthOf(selectedWorkPackage().getByText(type).element()));
      await expect.element(workPackageField()).toHaveAttribute('title', `PROJ-321 · ${type} · ${subject}`);
    });
  });

  it('keeps a long subject within the dialog', async () => {
    const subject = 'Test'.repeat(40);
    answerSearchWith([{ ...mockAttributeWorkPackage, subject }]);
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Test', subject);
    await pickAttribute('Subject');

    const reference = selectedWorkPackage().getByText('Feature').element();
    expect(reference.getBoundingClientRect().width).toBeGreaterThan(reference.getBoundingClientRect().height);
    const layer = selectedWorkPackage().element();
    expect(layer.scrollWidth).toBeLessThanOrEqual(layer.clientWidth);
    const box = attributePreview().element();
    expect(box.scrollWidth).toBeLessThanOrEqual(box.clientWidth);
  });

  it('inserts the chosen attribute with what it should show', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Status');

    await expect.element(attributePreview()).toHaveTextContent('In progress');
    expect(getComputedStyle(insertAttributeButton().element()).backgroundColor).toBe('rgb(31, 136, 61)');
    await userEvent.click(page.getByRole('radio', { name: 'Label + value' }));
    await expect.element(attributePreview()).toHaveTextContent('Status: In progress');

    await userEvent.click(insertAttributeButton());

    await expect.element(dialog()).not.toBeInTheDocument();
    expect(attributeProps()).toEqual([
      { wpid: '321', displayId: 'PROJ-321', attribute: 'status', display: 'both' },
    ]);
    await expect.element(page.getByRole('button', { name: 'Status: In progress' })).toBeVisible();
  });

  it('previews a date in the date format of the user, asking for it only for dates', async () => {
    const asked = await requestsDuring('/api/v3/configuration', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Status');
      await expect.element(attributePreview()).toHaveTextContent('In progress');
    });
    expect(asked).toEqual([]);

    await pickAttribute('Start date');

    await expect.element(attributePreview()).toHaveTextContent('14.09.2026');
  });

  it('references a custom field by its name', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Content owner');
    await userEvent.click(insertAttributeButton());

    await vi.waitFor(() => expect(attributeProps()[0]).toMatchObject({ attribute: 'Content owner', display: 'value' }));
  });

  it('previews and inserts the spent units, which the work package only links to', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Spent units');

    await expect.element(attributePreview()).toHaveTextContent('1 Work phone, 2.5 Car kilometers');
    await userEvent.click(insertAttributeButton());

    await expect.element(page.getByRole('button', { name: '1 Work phone, 2.5 Car kilometers' })).toBeVisible();
  });

  it('previews the spent units as loading until they arrive', async () => {
    let answer:() => void = () => {};
    const answered = new Promise<void>((resolve) => { answer = resolve; });
    worker.use(http.get(`http://localhost:3000${SPENT_UNITS_HREF}`, async () => {
      await answered;
      return HttpResponse.json(mockSpentUnits);
    }));
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Spent units');

    await expect.element(attributePreview()).toHaveTextContent('Spent units…');
    answer();
    await expect.element(attributePreview()).toHaveTextContent('1 Work phone, 2.5 Car kilometers');
  });

  it('previews spent units that cannot be loaded as unavailable, and still inserts them', async () => {
    worker.use(http.get(`http://localhost:3000${SPENT_UNITS_HREF}`, () => new HttpResponse(null, { status: 500 })));
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Spent units');

    await expect.element(attributePreview()).toHaveTextContent('Unavailable: error');
    await expect.element(attributePreview()).not.toHaveTextContent('Choose a work package and an attribute');
    await expect.element(insertAttributeButton()).toBeEnabled();
    await userEvent.click(insertAttributeButton());

    await vi.waitFor(() => expect(attributeProps()[0]).toMatchObject({ attribute: 'costsByType' }));
    await expect.element(page.getByRole('button', { name: 'Unavailable: error' })).toBeVisible();
  });

  it('previews only the label of the spent units without loading them, until their value is asked for', async () => {
    worker.use(http.get(`http://localhost:3000${SPENT_UNITS_HREF}`, () => new HttpResponse(null, { status: 500 })));
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');

    const requests = await requestsDuring(SPENT_UNITS_HREF, async () => {
      await userEvent.click(page.getByRole('radio', { name: 'Label', exact: true }));
      await pickAttribute('Spent units');
      await expect.element(attributePreview().getByText('Spent units', { exact: true })).toBeVisible();
    });
    expect(requests).toEqual([]);

    await userEvent.click(page.getByRole('radio', { name: 'Value', exact: true }));
    await expect.element(attributePreview()).toHaveTextContent('Unavailable: error');
  });

  it('leaves nothing behind when cancelled', async () => {
    await openWorkPackageAttributeDialog();
    await userEvent.click(page.getByRole('button', { name: 'Cancel' }));

    await expect.element(dialog()).not.toBeInTheDocument();
    expect(editor.document[0].content).toEqual([]);
  });

  it('closes on Escape', async () => {
    await openWorkPackageAttributeDialog();
    await userEvent.keyboard('{Escape}');

    await expect.element(dialog()).not.toBeInTheDocument();
    expect(attributeProps()).toEqual([]);
  });

  it('keeps a filled form when the overlay is clicked, and drops an untouched one', async () => {
    const clickOverlay = () => userEvent.click(page.getByTestId('create-wp-overlay'), { position: { x: 5, y: 5 } });
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');

    await clickOverlay();
    await expect.element(dialog()).toBeVisible();
    await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-321FeatureRedesign onboarding flow');

    await userEvent.click(page.getByRole('button', { name: 'Remove selection' }));
    await clickOverlay();
    await expect.element(dialog()).not.toBeInTheDocument();
  });

  it('keeps a chosen display when the overlay is clicked before a work package is chosen', async () => {
    await openWorkPackageAttributeDialog();
    await userEvent.click(page.getByRole('radio', { name: 'Label', exact: true }));

    await userEvent.click(page.getByTestId('create-wp-overlay'), { position: { x: 5, y: 5 } });
    await expect.element(dialog()).toBeVisible();
    await expect.element(page.getByRole('radio', { name: 'Label', exact: true })).toHaveAttribute('aria-checked', 'true');
  });

  it('keeps a filled form on Escape', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Status');

    await userEvent.keyboard('{Escape}');
    await expect.element(dialog()).toBeVisible();
    await expect.element(attributePreview()).toHaveTextContent('In progress');
  });

  it('drops an untouched prefilled form when the overlay is clicked', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Status');
    await userEvent.click(insertAttributeButton());
    await expect.element(dialog()).not.toBeInTheDocument();

    await userEvent.keyboard('{End}');
    await openWorkPackageAttributeDialog();
    await expect.element(page.getByText('Prefilled with your last selection')).toBeVisible();

    await userEvent.click(page.getByTestId('create-wp-overlay'), { position: { x: 5, y: 5 } });
    await expect.element(dialog()).not.toBeInTheDocument();
  });

  it('says so when the attributes cannot be loaded, and loads them again on request', async () => {
    loadServerErrorWorkPackages(mockAttributeWorkPackage.id);
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');

    await expect.element(page.getByRole('alert')).toHaveTextContent('The attributes of PROJ-321 could not be loaded. Try again');
    await expect.element(page.getByPlaceholder('Attributes unavailable')).toBeDisabled();

    worker.resetHandlers();
    await userEvent.click(page.getByRole('button', { name: 'Try again' }));

    await expect.element(page.getByRole('alert')).not.toBeInTheDocument();
    await pickAttribute('Status');
    await expect.element(attributePreview()).toHaveTextContent('In progress');
  });

  it('says so when another work package lacks the chosen attribute', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Assignee');

    await pickWorkPackage('beta', 'Public beta');

    await expect.element(page.getByText('"Assignee" is not available on PROJ-654. Choose another attribute.')).toBeVisible();
    await expect.element(insertAttributeButton()).toBeDisabled();
  });

  it('switches what an inserted attribute shows from its menu', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Status');
    await userEvent.click(insertAttributeButton());

    await userEvent.click(page.getByRole('button', { name: 'In progress' }));
    await userEvent.click(page.getByRole('menuitem', { name: 'Change what is shown: Value' }));
    await expect.element(page.getByRole('menuitemradio', { name: 'Value', exact: true })).toHaveAttribute('aria-checked', 'true');
    await userEvent.click(page.getByRole('menuitemradio', { name: 'Label', exact: true }));

    await expect.element(page.getByRole('button', { name: 'Status', exact: true })).toBeVisible();
    await expect.element(page.getByTestId('popover-content')).not.toBeInTheDocument();
    expect(attributeProps()[0]).toMatchObject({ display: 'label' });
  });

  it('keeps the results in the list while it closes after a pick', async () => {
    await openWorkPackageAttributeDialog();
    await userEvent.fill(workPackageField(), 'Redesign');
    await userEvent.click(page.getByRole('option', { name: /Redesign onboarding flow/ }));

    expect(document.body.textContent).not.toContain('No results');
  });

  it('keeps the picked work package until another one is picked', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await expect.element(workPackageField()).toHaveValue('');
    await expect.element(workPackageField()).toHaveAttribute('aria-describedby', 'op-bn-wp-attribute-work-package-selected');

    const marking = () => getComputedStyle(selectedWorkPackage().element().firstElementChild!).backgroundColor;
    const unmarked = marking();
    await userEvent.click(workPackageField());
    expect(marking()).not.toBe(unmarked);
    await userEvent.keyboard('be');
    await expect.element(selectedWorkPackage()).not.toBeInTheDocument();
    await expect.element(workPackageField()).toHaveValue('be');
    await userEvent.keyboard('{Escape}');
    await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-321FeatureRedesign onboarding flow');

    await userEvent.fill(workPackageField(), 'beta');
    await expect.element(page.getByRole('option', { name: /Public beta/ })).toBeVisible();
    await userEvent.keyboard('{Escape}');

    await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-321FeatureRedesign onboarding flow');
    await expect.element(dialog()).toBeVisible();

    await userEvent.fill(workPackageField(), 'beta');
    await userEvent.click(page.getByRole('radio', { name: 'Label', exact: true }));
    await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-321FeatureRedesign onboarding flow');
  });

  it('offers the attributes in alphabetical order, to be picked and not typed', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');

    const attributeField = page.getByRole('combobox', { name: 'Attribute' });
    await expect.element(attributeField).toHaveAttribute('readonly');
    expect(getComputedStyle(attributeField.element()).cursor).toBe('pointer');

    await userEvent.click(attributeField);
    await expect.element(page.getByRole('option', { name: 'Status' })).toBeVisible();

    const labels = page.getByRole('option').elements().map((option) => option.textContent);
    const byLetter = labels.slice(0, -1);
    expect(byLetter).toEqual([...byLetter].sort(new Intl.Collator('en', { sensitivity: 'base' }).compare));
    expect(labels.slice(0, 2)).toEqual(['Accountable', 'Approved']);
    expect(labels.at(-1)).toBe('% Complete');

    await userEvent.keyboard('s');
    await expect.element(attributeField).toHaveAttribute('aria-activedescendant', `op-bn-wp-attribute-select-list-option-${labels.indexOf('Spent units')}`);
  });

  it('prefills the next invocation with the previous choice, which can be cleared', async () => {
    await openWorkPackageAttributeDialog();
    await pickWorkPackage('Redesign', 'Redesign onboarding flow');
    await pickAttribute('Status');
    await userEvent.click(page.getByRole('radio', { name: 'Label + value' }));
    await userEvent.click(insertAttributeButton());
    await expect.element(dialog()).not.toBeInTheDocument();

    await userEvent.keyboard('{End}');
    await openWorkPackageAttributeDialog();

    await expect.element(page.getByText('Prefilled with your last selection')).toBeVisible();
    await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-321FeatureRedesign onboarding flow');
    await expect.element(attributePreview()).toHaveTextContent('Status: In progress');
    await expect.element(page.getByRole('radio', { name: 'Label + value' })).toHaveAttribute('aria-checked', 'true');

    await userEvent.click(page.getByRole('button', { name: 'Clear' }));

    await expect.element(page.getByText('Prefilled with your last selection')).not.toBeInTheDocument();
    await expect.element(selectedWorkPackage()).not.toBeInTheDocument();
    await expect.element(workPackageField()).toHaveValue('');
    await vi.waitFor(() => expect(document.activeElement).toBe(workPackageField().element()));
    await expect.element(page.getByRole('radio', { name: 'Value', exact: true })).toHaveAttribute('aria-checked', 'true');
    await expect.element(attributePreview()).toHaveTextContent('Choose a work package and an attribute');
  });

  describe('work package field', () => {
    const resultList = () => page.getByRole('listbox', { name: 'Work package' });
    const toggle = () => page.getByTestId('op-bn-wp-attribute-work-package-toggle');
    const deselectButton = () => page.getByTestId('op-bn-wp-attribute-work-package-clear');
    const result = (subject:string) => page.getByRole('option', { name: new RegExp(subject) });

    it('removes the chosen work package and keeps the attribute for the next one', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Status');

      await expect.element(deselectButton()).toHaveAccessibleName('Remove selection');
      await userEvent.click(deselectButton());

      await expect.element(selectedWorkPackage()).not.toBeInTheDocument();
      await expect.element(workPackageField()).toHaveValue('');
      await vi.waitFor(() => expect(document.activeElement).toBe(workPackageField().element()));
      await expect.element(insertAttributeButton()).toBeDisabled();

      await pickWorkPackage('beta', 'Public beta');
      await expect.element(attributePreview()).toHaveTextContent('Scheduled');
    });

    it('removes a prefilled work package', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Status');
      await userEvent.click(insertAttributeButton());
      await userEvent.keyboard('{End}');
      await openWorkPackageAttributeDialog();
      await expect.element(selectedWorkPackage()).toBeVisible();

      await userEvent.click(deselectButton());

      await expect.element(selectedWorkPackage()).not.toBeInTheDocument();
      await expect.element(page.getByText('Prefilled with your last selection')).not.toBeInTheDocument();
      await expect.element(insertAttributeButton()).toBeDisabled();
    });

    it('removes the chosen work package with Backspace', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');

      await userEvent.keyboard('{Backspace}');

      await expect.element(selectedWorkPackage()).not.toBeInTheDocument();
      await expect.element(deselectButton()).not.toBeInTheDocument();
    });

    it('keeps the chosen work package clear of its buttons', async () => {
      const subject = 'Test'.repeat(40);
      answerSearchWith([{ ...mockAttributeWorkPackage, subject }]);
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Test', subject);

      const layer = selectedWorkPackage().element().getBoundingClientRect();
      expect(layer.right).toBeLessThanOrEqual(deselectButton().element().getBoundingClientRect().left);
    });

    it('opens and closes the results with its arrows', async () => {
      await openWorkPackageAttributeDialog();
      await userEvent.fill(workPackageField(), 'Redesign');
      await expect.element(resultList()).toBeVisible();

      await userEvent.click(toggle());

      await expect.element(resultList()).not.toBeInTheDocument();
      await expect.element(workPackageField()).toHaveValue('Redesign');

      await userEvent.click(toggle());

      await expect.element(result('Redesign onboarding flow')).toBeVisible();
    });

    it('opens nothing with its arrows before a search', async () => {
      await openWorkPackageAttributeDialog();

      await userEvent.click(toggle());

      await expect.element(resultList()).not.toBeInTheDocument();
      await vi.waitFor(() => expect(document.activeElement).toBe(workPackageField().element()));
    });

    it('reopens the results of the last search with its arrows to correct a pick', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await expect.element(resultList()).not.toBeInTheDocument();

      await userEvent.click(toggle());

      await expect.element(workPackageField()).toHaveValue('Redesign');
      await expect.element(result('Redesign onboarding flow')).toHaveAttribute('aria-selected', 'true');
      await userEvent.click(result('Public beta'));

      await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-654MilestonePublic beta');
    });

    it('keeps the chosen work package when its results are opened and closed again', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');

      await userEvent.click(toggle());
      await expect.element(resultList()).toBeVisible();
      await userEvent.click(toggle());

      await expect.element(resultList()).not.toBeInTheDocument();
      await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-321FeatureRedesign onboarding flow');
      await expect.element(workPackageField()).toHaveValue('');
    });

    it('reopens the results of the last search with the down key, from the chosen one', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');

      await userEvent.keyboard('{ArrowDown}');

      await expect.element(workPackageField()).toHaveAttribute('aria-activedescendant', 'op-bn-wp-attribute-work-package-option-0');
      await userEvent.keyboard('{ArrowDown}{Enter}');

      await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-654MilestonePublic beta');
    });

    it('picks nothing from the results of the last search while they are closed', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await userEvent.keyboard('{ArrowDown}{ArrowDown}{Escape}');
      await expect.element(resultList()).not.toBeInTheDocument();

      await userEvent.keyboard('{Enter}');

      await expect.element(selectedWorkPackage()).toHaveTextContent('PROJ-321FeatureRedesign onboarding flow');
    });

    it('keeps the last search when the chosen work package is removed', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await userEvent.click(deselectButton());

      await userEvent.click(toggle());

      await expect.element(workPackageField()).toHaveValue('Redesign');
      await expect.element(result('Public beta')).toBeVisible();
    });
  });

  describe('long text', () => {
    function blocks() {
      return editor.document.map((block) => ({ type: (block as { type:string }).type, props: (block as { props?:unknown }).props }));
    }

    it('previews the long text as a block', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Description');
      await userEvent.click(page.getByRole('radio', { name: 'Label + value' }));

      await expect.element(attributePreview().getByText('Description')).toBeVisible();
      await expect.element(attributePreview().getByText('notes')).toHaveProperty('tagName', 'STRONG');
    });

    it('grows the dialog to its preview rather than jumping onto it', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Subject');
      const panel = dialog().element();
      await untilStill(panel);
      const before = panel.getBoundingClientRect().height;

      const recorded = recordFrames(() => panel.getBoundingClientRect().height);
      await pickAttribute('Description');
      await expect.element(attributePreview().getByText('notes')).toBeVisible();
      await untilStill(panel);
      recorded.stop();

      const after = panel.getBoundingClientRect().height;
      expect(after).toBeGreaterThan(before);
      expect(recorded.frames.filter((height) => height > before && height < after).length).toBeGreaterThan(0);
    });

    it('takes the place of an empty line', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Description');
      await userEvent.click(insertAttributeButton());

      await expect.element(dialog()).not.toBeInTheDocument();
      expect(blocks()[0]).toEqual({
        type: 'openProjectWorkPackageAttributeBlock',
        props: { wpid: '321', displayId: 'PROJ-321', attribute: 'description', display: 'value' },
      });
      await expect.element(page.getByText('Kick-off')).toBeVisible();
    });

    it('follows a line that holds more', async () => {
      await openEditorAndType('Before /attribute');
      await userEvent.click(page.getByText('Work package attribute').first());
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Description');
      await userEvent.click(insertAttributeButton());

      await expect.element(dialog()).not.toBeInTheDocument();
      expect(editor.document[0].content).toEqual([{ type: 'text', text: 'Before ', styles: {} }]);
      expect(blocks()[1].type).toBe('openProjectWorkPackageAttributeBlock');
    });

    it('splits the line it is inserted in the middle of', async () => {
      await openEditorAndType('Before after');
      await expect.element(page.getByText('Before after')).toBeVisible();
      await userEvent.keyboard('{ArrowLeft>5/}');
      await userEvent.keyboard('/attribute');
      await userEvent.click(page.getByText('Work package attribute').first());
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Description');
      await userEvent.click(insertAttributeButton());

      await expect.element(dialog()).not.toBeInTheDocument();
      expect(blocks().map(({ type }) => type)).toEqual(['paragraph', 'openProjectWorkPackageAttributeBlock', 'paragraph']);
      expect(editor.document[0].content).toEqual([{ type: 'text', text: 'Before ', styles: {} }]);
      expect(editor.document[2].content).toEqual([{ type: 'text', text: 'after', styles: {} }]);
    });

    function selectionMarks() {
      const frame = document.querySelector('.op-bn-wp-attribute-block')!;
      const marked = Array.from(document.querySelectorAll('.ProseMirror-selectednode'))
        .filter((node) => node.contains(frame))
        .map((node) => getComputedStyle(node))
        .filter((style) => style.outlineStyle !== 'none' || style.backgroundColor !== 'rgba(0, 0, 0, 0)');
      return { ring: getComputedStyle(frame).boxShadow !== 'none', other: marked.length };
    }

    it('marks itself once when selected with the keys or the pointer', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Description');
      await userEvent.click(insertAttributeButton());
      await expect.element(page.getByText('Kick-off')).toBeVisible();

      editor.insertBlocks([{ type: 'paragraph', content: 'Above' }], editor.document[0], 'before');
      await userEvent.click(page.getByText('Above'));
      await userEvent.keyboard('{End}{ArrowDown}');
      await vi.waitFor(() => expect(selectionMarks()).toEqual({ ring: true, other: 0 }));

      await userEvent.click(page.getByText('Kick-off'));
      await expect.element(page.getByTestId('popover-content')).toBeVisible();
      expect(selectionMarks()).toEqual({ ring: true, other: 0 });
    });

    it('selects no text when clicked', { tags: ['webkit'] }, async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Description');
      await userEvent.click(insertAttributeButton());

      await userEvent.click(page.getByText('Kick-off'));

      await expect.element(page.getByTestId('popover-content')).toBeVisible();
      const selected = document.getSelection()?.toString() ?? '';
      expect(selected).not.toContain('Kick-off');
      expect(getComputedStyle(page.getByText('Kick-off').element()).webkitUserSelect).toBe('none');
    });

    it('keeps the blocks nested in an empty line', async () => {
      editor.insertBlocks(
        [{ type: 'paragraph', content: [], children: [{ type: 'paragraph', content: 'Nested' }] }],
        editor.document[0],
        'before',
      );
      await expect.element(page.getByText('Nested')).toBeVisible();
      const parent = page.getByText('Nested').element().closest('[data-node-type="blockOuter"]')!
        .parentElement!.closest('[data-node-type="blockOuter"]')!.querySelector('[data-content-type="paragraph"]')!;
      await userEvent.click(parent);
      await userEvent.keyboard('/attribute');
      await userEvent.click(page.getByText('Work package attribute').first());
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Description');
      await userEvent.click(insertAttributeButton());

      await expect.element(page.getByText('Kick-off')).toBeVisible();
      await expect.element(page.getByText('Nested')).toBeVisible();
    });

    it('switches what it shows from its menu', async () => {
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await pickAttribute('Description');
      await userEvent.click(insertAttributeButton());

      await userEvent.click(page.getByText('Kick-off'));
      await userEvent.click(page.getByRole('menuitem', { name: /^Change what is shown/ }));
      await userEvent.click(page.getByRole('menuitemradio', { name: 'Label + value' }));

      await expect.element(page.getByText('Description', { exact: true })).toBeVisible();
      expect(blocks()[0].props).toMatchObject({ display: 'both' });
    });
  });

  describe('in an editor without the long text block', () => {
    it('offers no long text attributes', async () => {
      await cleanup();
      renderEditor({
        schema: BlockNoteSchema.create().extend({
          inlineContentSpecs: { openProjectWorkPackageAttributeInline: openProjectWorkPackageAttributeInlineSpec },
        }),
      });
      await openWorkPackageAttributeDialog();
      await pickWorkPackage('Redesign', 'Redesign onboarding flow');
      await userEvent.click(page.getByRole('combobox', { name: 'Attribute' }));

      await expect.element(page.getByRole('option', { name: 'Status' })).toBeVisible();
      expect(page.getByRole('option', { name: 'Description' }).elements()).toHaveLength(0);
    });
  });
});
