import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { OpenProjectApiError } from '../../../lib/services/openProjectApi/errors';
import * as projectsApi from '../../../lib/services/openProjectApi/projects';
import { cachedProject, clearProjectCache, loadProject } from '../../../lib/services/projectLoader';
import { mockOtherProject, mockProject, mockProjectSchema } from '../../mocks/projectAttributes';

describe('projectLoader', () => {
  const fetchProject = vi.spyOn(projectsApi, 'fetchProject');
  const fetchProjects = vi.spyOn(projectsApi, 'fetchProjects');
  const fetchProjectSchema = vi.spyOn(projectsApi, 'fetchProjectSchema');

  beforeEach(() => {
    clearProjectCache();
    fetchProjects.mockImplementation(async (ids) => [mockProject, mockOtherProject].filter(({ id }) => ids.includes(id)));
    fetchProjectSchema.mockResolvedValue(mockProjectSchema);
  });

  afterEach(() => vi.clearAllMocks());

  it('names only the custom fields enabled for the project', async () => {
    const { schema } = await loadProject('11');
    const { schema: otherSchema } = await loadProject('12');

    expect(Object.keys(schema)).toEqual(expect.arrayContaining(['name', 'status', 'customField1', 'customField2']));
    expect(schema).not.toHaveProperty('customField3');
    expect(otherSchema).toHaveProperty('customField3');
    expect(otherSchema).not.toHaveProperty('customField1');
  });

  it('asks once for all projects and for the schema they share', async () => {
    await Promise.all([loadProject('11'), loadProject('11'), loadProject('12')]);
    await loadProject('11');

    expect(fetchProjects.mock.calls).toEqual([[[11, 12]]]);
    expect(fetchProject).not.toHaveBeenCalled();
    expect(fetchProjectSchema).toHaveBeenCalledTimes(1);
    expect(cachedProject('11')?.project).toBe(mockProject);
  });

  it('does not ask by id again for a project loaded by its identifier', async () => {
    fetchProject.mockResolvedValue(mockProject);

    await loadProject('apollo');

    await expect(loadProject('11')).resolves.toMatchObject({ project: mockProject });
    expect(fetchProject).toHaveBeenCalledTimes(1);
    expect(fetchProjects).not.toHaveBeenCalled();
  });

  it('rejects a project missing from the answer as not found and loads the others', async () => {
    const missing = loadProject('404');

    await expect(loadProject('11')).resolves.toMatchObject({ project: mockProject });
    await expect(missing).rejects.toBeInstanceOf(OpenProjectApiError);
    await expect(missing).rejects.toHaveProperty('responseStatus', 404);
  });

  it('fails only the project that breaks the batch', async () => {
    const failure = new OpenProjectApiError('HTTP error! status: 500', 500);
    fetchProjects.mockImplementation(async (ids) => (ids.includes(12) ? Promise.reject(failure) : [mockProject]));

    const [loaded, broken] = await Promise.allSettled([loadProject('11'), loadProject('12')]);

    expect(loaded).toMatchObject({ value: { project: mockProject } });
    expect(broken).toMatchObject({ reason: failure });
    expect(cachedProject('12')).toBeUndefined();
  });

  it('asks again after a failed load', async () => {
    fetchProjectSchema.mockRejectedValueOnce(new Error('offline'));

    await expect(loadProject('11')).rejects.toThrow('offline');
    expect(cachedProject('11')).toBeUndefined();

    await expect(loadProject('11')).resolves.toMatchObject({ project: mockProject });
  });
});
