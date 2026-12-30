// Keeps the filter for the ids short enough for any proxy's URL limit.
const IDS_PER_BATCH = 100;

interface Batch<Loaded> {
  ids:Set<number>;
  loaded:Promise<Loaded>;
}

/**
 * Loads the resources asked for within one task together. If their batch fails,
 * each of them is loaded on its own, so that a broken one does not take the
 * others down with it.
 */
export function createBatchLoader<Loaded>(loadAll:(ids:number[]) => Promise<Loaded>):(id:number) => Promise<Loaded> {
  let nextBatch:Batch<Loaded> | null = null;

  function openBatch():Batch<Loaded> {
    const ids = new Set<number>();
    const batch:Batch<Loaded> = {
      ids,
      // Waits for the other node views of the document to ask for theirs.
      loaded: new Promise((resolve) => { setTimeout(resolve, 0); }).then(() => {
        if (nextBatch === batch) nextBatch = null;
        return loadAll([...ids]);
      }),
    };
    return batch;
  }

  return (id) => {
    if (!nextBatch || nextBatch.ids.size >= IDS_PER_BATCH) nextBatch = openBatch();

    nextBatch.ids.add(id);
    return nextBatch.loaded.catch(() => loadAll([id]));
  };
}
