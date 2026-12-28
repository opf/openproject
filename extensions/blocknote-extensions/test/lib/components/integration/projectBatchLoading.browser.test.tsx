import { http, HttpResponse } from 'msw';
import { afterEach, describe, expect, it } from 'vitest';
import { page } from 'vitest/browser';
import { renderEditor } from '../../../helpers/renderEditor';
import { requestsDuring } from '../../../helpers/requestHelpers';
import { worker } from '../../../mocks/browser';

const nameOf = (projectId:string) => ({
  type: 'openProjectProjectAttributeInline',
  props: { projectId, identifier: `project-${projectId}`, attribute: 'name', display: 'value' },
});

const renderNamesOf = (...ids:string[]) => renderEditor({
  initialContent: ids.map((id) => ({ type: 'paragraph', content: [nameOf(id)] })),
});

describe('Loading the projects of a document', () => {
  afterEach(() => worker.resetHandlers());

  it('loads all of them with a single request and shows a missing one as unavailable', async () => {
    const requests = await requestsDuring('/api/v3/workspaces?', async () => {
      renderNamesOf('11', '12', '404', '11');

      await expect.element(page.getByText('Apollo program').first()).toBeVisible();
      await expect.element(page.getByText('Gemini')).toBeVisible();
      await expect.element(page.getByText('Project unavailable: no permission')).toBeVisible();
    });

    expect(requests).toHaveLength(1);
  });

  it('shows the error only on the project that breaks the batch', async () => {
    worker.use(http.get('http://localhost:3000/api/v3/workspaces', ({ request }) => (
      new URL(request.url).searchParams.get('filters')!.includes('"12"') ? HttpResponse.json({}, { status: 500 }) : undefined
    )));

    renderNamesOf('11', '12');

    await expect.element(page.getByText('Apollo program')).toBeVisible();
    await expect.element(page.getByText('Unavailable: error')).toBeVisible();
  });
});
