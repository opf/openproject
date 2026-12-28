import { describe, expect, it, vi } from 'vitest';
import { createBatchLoader } from '../../../lib/utils/batchLoader';

const upTo = (count:number) => Array.from({ length: count }, (_, index) => index + 1);
const nextTask = () => new Promise((resolve) => { setTimeout(resolve, 0); });

function loaderFailingOn(...broken:number[]) {
  const loadAll = vi.fn(async (ids:number[]) => {
    const failing = ids.find((id) => broken.includes(id));
    if (failing !== undefined) throw new Error(`${failing} is broken`);
    return new Set(ids);
  });
  return { loadAll, load: createBatchLoader(loadAll) };
}

const askedFor = (loadAll:ReturnType<typeof loaderFailingOn>['loadAll']) => loadAll.mock.calls.map(([ids]) => ids);

describe('createBatchLoader', () => {
  it('loads what is asked for within one task together', async () => {
    const { load, loadAll } = loaderFailingOn();

    await Promise.all([load(1), load(2), load(1)]);

    expect(askedFor(loadAll)).toEqual([[1, 2]]);
  });

  it('opens another batch for what is asked for later', async () => {
    const { load, loadAll } = loaderFailingOn();

    const first = load(1);
    await nextTask();
    await Promise.all([first, load(2)]);

    expect(askedFor(loadAll)).toEqual([[1], [2]]);
  });

  it('splits a long list into batches of a hundred', async () => {
    const { load, loadAll } = loaderFailingOn();

    const loaded = await Promise.all(upTo(250).map(load));

    expect(askedFor(loadAll).map((ids) => ids.length)).toEqual([100, 100, 50]);
    expect(upTo(250).every((id, index) => loaded[index].has(id))).toBe(true);
  });

  it('fails only what is broken and leaves the other batches alone', async () => {
    const { load, loadAll } = loaderFailingOn(150);

    const results = await Promise.allSettled(upTo(250).map(load));

    expect(results.flatMap(({ status }, index) => (status === 'rejected' ? [index + 1] : []))).toEqual([150]);
    expect(results[149]).toMatchObject({ reason: new Error('150 is broken') });
    expect(askedFor(loadAll).filter((ids) => ids.length === 1)).toEqual(upTo(100).map((index) => [index + 100]));
  });
});
