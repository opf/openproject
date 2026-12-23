import { cachedWorkPackage, loadWorkPackage } from '../services/workPackageLoader';
import { useLoadedResource } from './useLoadedResource';

const workPackageLoader = { cached: cachedWorkPackage, load: loadWorkPackage };

export function useWorkPackage(wpid:number|undefined) {
  const { loaded, ...state } = useLoadedResource(wpid, workPackageLoader);

  return { workPackage: loaded, ...state };
}
