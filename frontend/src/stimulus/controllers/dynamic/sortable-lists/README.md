# Sortable lists selection

## Consumer wiring

Batch selection is opt-in per sortable root through `selectionEnabled`. The root
sets `announcementScope` for its translation vocabulary and
`selectionDescriptionId` for one shared description element. Selected items
reference that description through `aria-describedby` on their focus host.

A root that only needs batch selection carries
`data-sortable-lists-drag-disabled`: its items register no drag source, while
the selection gestures keep working. They stay orderable, since orderability is
what makes them selectable.

Items declare `mobility`: `fixed`, `confined`, or `free`. Mobility gates dragging,
selection eligibility, and positional moves. A missing value defaults to `free`;
an unrecognized value resolves to `fixed`. Structural rows such as “Show more”
are not sortable items and do not participate in selection.

## Virtual lists

A virtual viewport can participate as a single-type list by setting
`data-sortable-lists-selection-type` and `data-virtual-keys`. The keys are a
JSON array of string IDs in filtered list order. Every member must be
selectable. Each page supplies the corresponding `data-virtual-key` on each
row. A mismatch triggers a frame refresh.

The root owns selection across lists. Each newly mounted row gets its
selection marker and accessible description from that model. Evicting a row
leaves membership and the range anchor intact. Replacing the list or
changing its index reconciles membership. The optional `selectionCount`
target shows the root's total, including unmounted items.

Shift ranges and Ctrl/Cmd+A use the complete index. A destination menu
receives the selected IDs in list order. If a batch exceeds the move limit,
the root reports the limit before requesting the menu. Dragging and
positional moves require mounted rows and remain disabled for batches
containing virtual items.

## Model and ownership

- [BatchSelection](../../../../common/batch-selection.ts) stores membership,
  the anchor, and the baseline preserved while resizing a range. It has no
  framework or DOM dependency.
- [selection.ts](selection.ts) resolves candidates, ranges, live document order,
  and presentation.
- [selection-orchestrator.ts](selection-orchestrator.ts) interprets gestures
  through a narrow host interface and imports no Stimulus.
- [menu-events.ts](menu-events.ts) reports when a card menu is opening, has
  opened and has closed, to the menu source and to each item.
- [rendered-menu-scope.ts](rendered-menu-scope.ts) is the scope a menu was
  rendered for: its count, and whether it still matches the live items.
- [move-menu.ts](move-menu.ts) is one card menu's move actions: which are
  shown, disabled, explained or locked for a given availability.

Selection identity is `(type, id)`. Each root must render exactly one instance
of each pair, and an item without a type is not a selection candidate. The
orchestrator permits one item type per batch; the model itself does not impose
that compatibility policy.

An item belongs to its nearest ancestor sortable root. Independently nested
roots are ownership boundaries. Item lookup, focus targets, and range resolution
must respect the owning item and list.

## Gestures and range sessions

Ctrl/Cmd-click toggles individual items and can build a sparse batch across
lists. The toggled item becomes the anchor even when deselected. Plain click
replaces the selection with the movable item while allowing its activation.

Shift-click, Shift+Space, and Shift+Arrow resize a range within the anchor's
list. Independent selections present when the range starts remain selected,
including selections in other lists. Repeated Shift gestures extend, shrink,
or reverse only the range's contribution. Without an anchor, or when Shift
crosses into another list, selection restarts at the acted-on item. Ranges
crossing unloaded or non-movable items are rejected without changing selection.

Ctrl/Cmd+A replaces the batch with loaded movable items of the focused item's
type in its list. A subsequent Shift gesture can narrow or reverse that
selection. An individual toggle starts a fresh range baseline.

Space toggles the focused item. Arrows move focus between items, including fixed
items; Home/End target the first/last movable item. Focus movement remains
available during a move, but selection mutations are blocked. Escape clears
selection and the anchor at document level, while respecting fields and overlays
that own the key.

Reconciliation prunes unavailable items and rebinds the anchor to its live list.
Losing the anchor or moving it to another list ends the range session; unchanged
reconciliation preserves it.

## Batch movement

Dragging a selected item moves the whole batch. The drag session
([drag-session.ts](drag-session.ts)) resolves the batch when the drag is first
permitted, freezes it in the preview callback and marks its rows at drag
start, so later selection changes do not change the submitted items.
Dragging an unselected item selects it, collapsing any wider selection.

A batch may drop only on a destination every member accepts. A `confined` member
limits the whole batch to its own list, so members confined to different lists
leave no common destination and the drag offers none. `fixed` items cannot join
a batch, and the one-type-per-batch rule above still applies.

A selection-enabled root with `collectionMoveUrl` submits ordered `ids[]` to the
collection move action for one dragged item or many. The root's
`moveAnnouncementScope` sets the translation vocabulary for move announcements,
independently of the selection's `announcementScope`.

A batch reordered within its list, by drag or by the move menu, stays selected
with its anchor so it can be moved again. A single item, a move to another list
and a move through a destination dialog clear the selection. A consumer whose
server reports moves made outside the root binds that event to
`sortable-lists#clearSelectionAfterMove`; the root skips the event for moves it
requested itself, so every successful Turbo Stream move response must carry it.

With `maxBatchSize` set, a drag of more items is refused before it starts and
the `batch_too_large` message of `moveAnnouncementScope` is shown as an error
toast.

## Presentation and feedback

`data-batch-selected` belongs on the sortable item element. In Backlogs this is
the row, while `aria-current` belongs on the card inside it and represents the
work package open in the details pane. Styles must account for those distinct
elements and states. Updating the current work package does not change batch
membership.

The drag states these controllers write — `data-drop-container` on the list,
`data-dragging` and `data-drop-position` on the item — are styled in
[drag_and_drop.sass](../../../../global_styles/content/drag_and_drop.sass),
keyed on the contract attributes rather than on any list's own markup. The
Angular directives in
[sortable-lists-engine.ts](../../../../common/drag-and-drop/sortable-lists-engine.ts)
write the same attributes onto hosts that carry none of those contract
attributes, and keep their own component styles.

A list that spaces its items apart has to publish the spacing as `--op-sortable-drop-gap`
for the drop indicator to be laid out in the gap instead of on an item's own
edge. We already integrate with `Primer::Alpha::Stack` which accepts a `gap:`
parameter.

Selection gestures announce membership changes, including changes that retain
the same count. Plain navigation clicks announce only when a wider batch
collapses. Rejected ranges and range restarts have distinct translation keys.
Tests use [keyed translation fixtures](testing/selection-translations.ts) to
assert the selected key and plural form without duplicating production copy.
