import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import { page, userEvent } from 'vitest/browser';
import { http, HttpResponse } from 'msw';
import { renderEditor } from '../../../helpers/renderEditor';
import { openBlockWorkPackageSearch, openEditorAndType } from '../../../helpers/editorHelpers';
import { mockWorkPackage } from '../../../mocks/handlers';
import { worker } from '../../../mocks/browser';

const WORK_PACKAGES_ENDPOINT = 'http://localhost:3000/api/v3/work_packages';
const SERVER_DEFAULT_PAGE_SIZE = 20;
const RESULT_LIMIT = 10;

const resultSubject = (index:number) => `Matching result ${index + 1}`;
const shownResults = () => page.getByText(/^Matching result \d+$/).all();

let requestedPageSizes:(string | null)[];

// Answers like OpenProject does: as many matches as the page holds, more exist than fit on one.
const serveManyMatches = () => worker.use(
  http.get(WORK_PACKAGES_ENDPOINT, ({ request }) => {
    const pageSize = new URL(request.url).searchParams.get('pageSize');
    requestedPageSizes.push(pageSize);

    const elements = Array.from({ length: Number(pageSize ?? SERVER_DEFAULT_PAGE_SIZE) }, (_, index) => ({
      ...mockWorkPackage,
      id: 2000 + index,
      displayId: `${2000 + index}`,
      subject: resultSubject(index),
    }));
    return HttpResponse.json({ total: 50, _embedded: { elements } });
  })
);

beforeEach(() => {
  requestedPageSizes = [];
  serveManyMatches();
});

afterEach(() => {
  worker.resetHandlers();
});

describe('Work package search - number of results', () => {
  it(`shows up to ${RESULT_LIMIT} results in the slash menu search`, async () => {
    renderEditor();

    const searchInput = await openBlockWorkPackageSearch();
    await userEvent.type(searchInput, 'Matching');

    await expect.element(page.getByText(resultSubject(RESULT_LIMIT - 1))).toBeInTheDocument();
    expect(shownResults()).toHaveLength(RESULT_LIMIT);
    expect(requestedPageSizes).toContain(String(RESULT_LIMIT));
    expect(requestedPageSizes).not.toContain(null);
  });

  it.each(['#', '##', '###', '####'])(`shows up to ${RESULT_LIMIT} results in the %s menu`, async (hashes) => {
    renderEditor();

    await openEditorAndType(`${hashes}Matching`);

    await expect.element(page.getByText(resultSubject(RESULT_LIMIT - 1))).toBeInTheDocument();
    expect(shownResults()).toHaveLength(RESULT_LIMIT);
    expect(requestedPageSizes).toContain(String(RESULT_LIMIT));
    expect(requestedPageSizes).not.toContain(null);
  });
});
