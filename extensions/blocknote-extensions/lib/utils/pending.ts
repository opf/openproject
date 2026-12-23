import { uniqueId } from './id';

const PENDING_PREFIX = 'pending:';

export interface PendingHandlers<Result> {
  onResolve:(result:Result) => void;
  onCancel:() => void;
}

export interface PendingRegistry<Result, Entry extends PendingHandlers<Result>> {
  get:(id:string) => Entry | undefined;
  register:(id:string, entry:Entry) => void;
  unregister:(id:string) => void;
}

export function makePendingId():string {
  return `${PENDING_PREFIX}${uniqueId()}`;
}

export function isPendingId(id:string):boolean {
  return id.startsWith(PENDING_PREFIX);
}

export function createPendingRegistry<
  Result,
  Entry extends PendingHandlers<Result> = PendingHandlers<Result>,
>():PendingRegistry<Result, Entry> {
  const entries = new Map<string, Entry>();

  return {
    get: (id) => (isPendingId(id) ? entries.get(id) : undefined),
    register: (id, entry) => {
      entries.set(id, {
        ...entry,
        onResolve: (result:Result) => {
          entries.delete(id);
          entry.onResolve(result);
        },
        onCancel: () => {
          entries.delete(id);
          entry.onCancel();
        },
      });
    },
    unregister: (id) => { entries.delete(id); },
  };
}
