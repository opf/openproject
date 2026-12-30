import type { HalCollection } from '../../openProjectTypes';
import { get } from './client';

interface Found<Element, Page> {
  elements:Element[];
  pages:Page[];
}

/**
 * Loads the given elements of a collection in as few requests as possible.
 * Those that do not exist or are not visible are missing from the result.
 */
export async function fetchByIds<Element extends { id:number }, Page extends HalCollection<Element> = HalCollection<Element>>(
  endpoint:string,
  ids:readonly number[],
  extraParams:Record<string, string> = {},
):Promise<Found<Element, Page>> {
  const wanted = new Set(ids.filter((id) => Number.isSafeInteger(id) && id > 0));
  const found:Found<Element, Page> = { elements: [], pages: [] };
  if (wanted.size === 0) return found;

  for (;;) {
    const params = new URLSearchParams({
      ...extraParams,
      filters: JSON.stringify([{ id: { operator: '=', values: [...wanted].map(String) } }]),
      sortBy: JSON.stringify([['id', 'asc']]),
      pageSize: String(wanted.size),
      offset: String(found.pages.length + 1),
    });
    const page = await get<Page>(`${endpoint}?${params.toString()}`);
    const elements = page._embedded?.elements ?? [];
    const total = page.total ?? elements.length;

    // With none of the ids valid, the API may drop the filter and answer with unrelated elements.
    if (total > wanted.size) return { elements: [], pages: [] };

    found.elements.push(...elements);
    found.pages.push(page);
    // The instance may cap the page size below the one asked for.
    if (elements.length === 0 || found.elements.length >= total) break;
  }

  return { ...found, elements: found.elements.filter(({ id }) => wanted.has(id)) };
}
