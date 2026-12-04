import { useEffect, useState } from 'react';
import type { HalElement } from '../openProjectTypes';
import { cachedLinkedCollection, loadLinkedCollection } from '../services/workPackageLoader';

export type LinkedCollection =
  | { state:'none' | 'loading' | 'error' }
  | { state:'ready'; elements:HalElement[] };

interface Settled {
  href:string;
  collection:LinkedCollection;
}

export function useLinkedCollection(href:string | undefined):LinkedCollection {
  const [settled, setSettled] = useState<Settled>();

  useEffect(() => {
    if (!href || cachedLinkedCollection(href)) return;

    let superseded = false;
    loadLinkedCollection(href).then(
      (elements) => { if (!superseded) setSettled({ href, collection: { state: 'ready', elements } }); },
      () => { if (!superseded) setSettled({ href, collection: { state: 'error' } }); },
    );

    return () => { superseded = true; };
  }, [href]);

  if (!href) return { state: 'none' };

  const cached = cachedLinkedCollection(href);
  if (cached) return { state: 'ready', elements: cached };

  return settled?.href === href ? settled.collection : { state: 'loading' };
}
