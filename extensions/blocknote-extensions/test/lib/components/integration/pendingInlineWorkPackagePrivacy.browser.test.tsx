import { describe, it, expect, vi, afterEach } from 'vitest';
import { render, cleanup } from 'vitest-browser-react';
import { page, userEvent } from 'vitest/browser';
import { InlineWorkPackage } from '../../../../lib/components/WorkPackage/Inline/InlineWorkPackage';
import { renderEditor } from '../../../helpers/renderEditor';
import type { AnyEditor } from '../../../../lib/editorTypes';

// Regression coverage for real-time collaboration privacy: a pending inline
// or block work package is only "resolvable" (shows a search dialog) on the
// client that inserted it. That gate lives entirely in a local, in-memory
// registry (`pendingWorkPackages`, `pendingBlockRegistry`) that is
// never synced — only the node's own props (wpid/size/displayId, or an
// empty block) travel over Yjs. These tests simulate what another
// collaborator's browser renders: the exact synced prop shape, but with no
// local registration for it.

afterEach(() => {
  cleanup();
});

describe('Pending inline work package/block privacy', () => {
  it('inline: renders nothing interactive for a pending inline WP that was never registered locally', async () => {
    render(
      <InlineWorkPackage
        inlineContent={{ props: { wpid: 'pending:not-registered-uuid', size: 's', displayId: '' } }}
        contentRef={vi.fn()}
      />,
    );

    // No search dialog for this "foreign" pending inline WP.
    await expect
      .element(page.getByPlaceholder('Search by work package ID or subject'))
      .not.toBeInTheDocument();
    // No accidental work package resolution/fetch either.
    await expect.element(page.getByText('Fix login bug')).not.toBeInTheDocument();

    // The inline WP element itself exists but is empty (an inert placeholder).
    const inlineWp = document.querySelector('.op-bn-inline-wp');
    expect(inlineWp).not.toBeNull();
    expect(inlineWp?.textContent).toBe('');
  });

  it.each([
    { type: 'openProjectWorkPackageInline', props: { wpid: 'pending:foreign' } },
    { type: 'openProjectWorkPackageAttributeInline', props: { wpid: 'pending:foreign' } },
    { type: 'openProjectProjectAttributeInline', props: { projectId: 'pending:foreign' } },
  ])('inline: typing next to a foreign pending $type keeps it', async (pending) => {
    let editor!:AnyEditor;
    renderEditor({
      initialContent: [{ type: 'paragraph', content: [pending, 'after'] }],
      onEditor: (created) => { editor = created; },
    });
    await expect.element(page.getByText('after')).toBeVisible();

    editor.focus();
    editor.setTextCursorPosition(editor.document[0], 'start');
    await userEvent.keyboard('{ArrowRight}');
    await userEvent.keyboard('typed');

    await expect.poll(() => JSON.stringify(editor.document[0].content)).toContain('typed');
    expect(editor.document[0].content).toContainEqual(expect.objectContaining({ type: pending.type }));
  });

  it('block: renders no search dropdown for a work package block that was never registered locally', async () => {
     
    let editor:any;
    renderEditor({ onEditor: (e) => { editor = e; } });
    await expect.element(page.getByRole('textbox')).toBeVisible();

    // Insert the block directly, bypassing insertBlockWorkPackage/pendingBlockRegistry.add —
    // exactly the state another collaborator's client sees after Yjs sync.
    editor.insertBlocks(
      [{ type: 'openProjectWorkPackageBlock', props: {} }],
      editor.document[0],
      'after',
    );

    await new Promise((r) => setTimeout(r, 300));

    await expect
      .element(page.getByPlaceholder('Search by work package ID or subject'))
      .not.toBeInTheDocument();
    expect(document.querySelector('input')).toBeNull();
    // No unavailable/error card either — the block genuinely has no wpid yet.
    await expect.element(page.getByText('Loading')).not.toBeInTheDocument();
    await expect.element(page.getByText('Error')).not.toBeInTheDocument();
  });
});
