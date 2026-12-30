// Kept for the document at hand alone: a page load drops it, a Turbo visit to
// another document misses the key.
function documentKey():string {
  return typeof window === 'undefined' ? '' : window.location.pathname;
}

export interface DocumentMemory<T> {
  recall:() => T | undefined;
  remember:(value:T) => void;
  forget:() => void;
}

export function createDocumentMemory<T>():DocumentMemory<T> {
  let remembered:{ document:string, value:T } | undefined;

  return {
    recall: () => (remembered?.document === documentKey() ? remembered.value : undefined),
    remember: (value) => { remembered = { document: documentKey(), value }; },
    forget: () => { remembered = undefined; },
  };
}
