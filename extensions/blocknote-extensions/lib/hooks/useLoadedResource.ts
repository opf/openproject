import { useEffect, useState } from 'react';
import { OpenProjectApiError } from '../services/openProjectApi/errors';

export interface ResourceLoader<Id, Loaded> {
  cached:(id:Id) => Loaded | undefined;
  load:(id:Id) => Promise<Loaded>;
}

// The loader is an effect dependency, so it has to stay the same between renders.
export function useLoadedResource<Id extends string | number, Loaded>(id:Id | undefined, { cached, load }:ResourceLoader<Id, Loaded>) {
  const [loaded, setLoaded] = useState<Loaded | null>(() => (id != null ? cached(id) ?? null : null));
  const [loading, setLoading] = useState(false);
  const [unauthorized, setUnauthorized] = useState(false);
  const [error, setError] = useState<string | null>(null);
  // A failed load leaves the loader, so another attempt asks the server again.
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setError(null);
    setUnauthorized(false);

    const known = id ? cached(id) : undefined;
    if (!id || known) {
      setLoaded(known ?? null);
      setLoading(false);
      return;
    }

    let superseded = false;
    setLoading(true);

    load(id)
      .then((data) => {
        if (!superseded) setLoaded(data);
      })
      .catch((error:unknown) => {
        if (superseded) return;
        if (error instanceof OpenProjectApiError && error.responseStatus === 404) {
          setUnauthorized(true);
        } else {
          setError((error as Error).message);
        }
        setLoaded(null);
      })
      .finally(() => {
        if (!superseded) setLoading(false);
      });

    return () => { superseded = true; };
  }, [id, attempt, cached, load]);

  return { loaded, loading, unauthorized, error, retry: () => setAttempt((count) => count + 1) };
}
