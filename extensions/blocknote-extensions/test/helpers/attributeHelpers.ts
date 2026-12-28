import { page, userEvent } from 'vitest/browser';

interface InlineNode { type:string, props?:Record<string, unknown> }

export interface EditorDocument { document:{ type:string, props?:Record<string, unknown>, content?:InlineNode[] }[] }

export const attributePropsIn = (editor:EditorDocument, type:string) => editor.document
  .flatMap((block) => block.content ?? [])
  .filter((node) => node.type === type)
  .map((node) => node.props);

export const attributePreview = () => page.getByTestId('insert-attribute-preview');
export const attributeField = () => page.getByRole('combobox', { name: 'Attribute' });
export const insertAttributeButton = () => page.getByRole('button', { name: 'Insert', exact: true });

export async function pickAttribute(name:string) {
  await userEvent.click(attributeField());
  await userEvent.click(page.getByRole('option', { name, exact: true }));
}

export function pasteHtml(html:string, text:string) {
  const editable = document.querySelector('.bn-editor');
  if (!(editable instanceof HTMLElement)) throw new Error('No [contenteditable] to paste into');
  const data = new DataTransfer();
  data.setData('text/html', html);
  data.setData('text/plain', text);
  editable.dispatchEvent(new ClipboardEvent('paste', { clipboardData: data, bubbles: true, cancelable: true }));
}

// CKEditor keeps attribute macros as plain text, so that is what it copies.
export function pasteFromCKEditor(text:string) {
  pasteHtml(text.split('\n').map((line) => `<p>${line.replace(/"/g, '&quot;')}</p>`).join(''), text);
}
