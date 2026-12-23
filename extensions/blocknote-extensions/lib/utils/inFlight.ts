export function track<Key, Loaded>(
  inFlight:Map<Key, Promise<Loaded>>,
  key:Key,
  load:Promise<Loaded>,
  store:(loaded:Loaded) => void,
):Promise<Loaded> {
  inFlight.set(key, load);
  // A load the cache was cleared under must not refill it.
  const isCurrent = () => inFlight.get(key) === load;
  load.then(
    (loaded) => {
      if (!isCurrent()) return;

      store(loaded);
      inFlight.delete(key);
    },
    () => {
      if (isCurrent()) inFlight.delete(key);
    }
  );

  return load;
}
