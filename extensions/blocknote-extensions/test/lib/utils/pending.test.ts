import { describe, it, expect, vi } from 'vitest';
import { createPendingRegistry, isPendingId, makePendingId } from '../../../lib/utils/pending';

function registered() {
  const registry = createPendingRegistry<string>();
  const id = makePendingId();
  const entry = { onResolve: vi.fn(), onCancel: vi.fn() };
  registry.register(id, entry);
  return { registry, id, entry };
}

describe('makePendingId', () => {
  it('makes a new pending id each time', () => {
    const first = makePendingId();

    expect(isPendingId(first)).toBe(true);
    expect(makePendingId()).not.toBe(first);
  });
});

describe('createPendingRegistry', () => {
  it('hands out what was registered for a pending id', () => {
    const { registry, id } = registered();

    expect(registry.get(id)).toBeDefined();
  });

  it('knows nothing of an id that is not pending', () => {
    const registry = createPendingRegistry<string>();
    registry.register('42', { onResolve: vi.fn(), onCancel: vi.fn() });

    expect(registry.get('42')).toBeUndefined();
  });

  it('keeps what an entry carries besides its handlers', () => {
    const registry = createPendingRegistry<string, { onResolve:() => void, onCancel:() => void, mode:string }>();
    const id = makePendingId();

    registry.register(id, { onResolve: vi.fn(), onCancel: vi.fn(), mode: 'create' });

    expect(registry.get(id)?.mode).toBe('create');
  });

  it('drops an entry once it is resolved, and passes the result on', () => {
    const { registry, id, entry } = registered();

    registry.get(id)!.onResolve('result');

    expect(entry.onResolve).toHaveBeenCalledWith('result');
    expect(registry.get(id)).toBeUndefined();
  });

  it('drops an entry once it is cancelled', () => {
    const { registry, id, entry } = registered();

    registry.get(id)!.onCancel();

    expect(entry.onCancel).toHaveBeenCalled();
    expect(registry.get(id)).toBeUndefined();
  });

  it('drops an entry on request without calling it', () => {
    const { registry, id, entry } = registered();

    registry.unregister(id);

    expect(registry.get(id)).toBeUndefined();
    expect(entry.onCancel).not.toHaveBeenCalled();
  });
});
