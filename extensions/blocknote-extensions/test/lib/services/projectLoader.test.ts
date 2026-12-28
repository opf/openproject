import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import * as projectsApi from '../../../lib/services/openProjectApi/projects';
import { cachedProject, clearProjectCache, loadProject } from '../../../lib/services/projectLoader';
import { mockOtherProject, mockProject, mockProjectSchema } from '../../mocks/projectAttributes';

describe('projectLoader', () => {
  const fetchProject = vi.spyOn(projectsApi, 'fetchProject');
  const fetchProjectSchema = vi.spyOn(projectsApi, 'fetchProjectSchema');

  beforeEach(() => {
    clearProjectCache();
    fetchProject.mockImplementation((id) => Promise.resolve(id === '11' ? mockProject : mockOtherProject));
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

  it('asks once for a project and for the schema all projects share', async () => {
    await Promise.all([loadProject('11'), loadProject('11'), loadProject('12')]);
    await loadProject('11');

    expect(fetchProject).toHaveBeenCalledTimes(2);
    expect(fetchProjectSchema).toHaveBeenCalledTimes(1);
    expect(cachedProject('11')?.project).toBe(mockProject);
  });

  it('does not ask by id again for a project loaded by its identifier', async () => {
    fetchProject.mockResolvedValue(mockProject);

    await loadProject('apollo');

    await expect(loadProject('11')).resolves.toMatchObject({ project: mockProject });
    expect(fetchProject).toHaveBeenCalledTimes(1);
  });

  it('asks again after a failed load', async () => {
    fetchProjectSchema.mockRejectedValueOnce(new Error('offline'));

    await expect(loadProject('11')).rejects.toThrow('offline');
    expect(cachedProject('11')).toBeUndefined();

    await expect(loadProject('11')).resolves.toMatchObject({ project: mockProject });
  });
});
