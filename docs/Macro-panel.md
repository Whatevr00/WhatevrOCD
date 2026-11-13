# Macro Panel

The Macro Panel module adds two conveniences to Blizzard's macro window. Toggle
it under WhatevrOCD's Modules settings. It is enabled by default.

The window expands to 480 by 700 UI units, with up to nine macro columns and a
taller command field below the list. The editor also uses the extra width. The layout
fits smaller screens without increasing the scale of icons or text. Disabling
the module restores Blizzard's original window size and layout.
The macro list uses the settings-style NineSlice inset with a warm dark fill
matched to the supplied reference (#221F1B). Icons have Blizzard's modern
action-bar frames. The slim modern scrollbar stays visible, with disabled
controls when everything fits. The mouse wheel moves one row at a time.

## Compact editor

The editor uses the macro list's warm background at 85% brightness, without an
added border. The fill stays inside the original full-window inset, which remains intact.
The command field retains its original Blizzard NineSlice backdrop and scrolling
edit box. Buttons use the modern
`SharedButtonTemplate`, with `SharedGoldRedButtonTemplate` for Save. Their borders,
pressed states, highlights, and disabled art come from WoW; the editor creates no
replacement border or fill textures.

The header groups the selected icon and name with **Edit name / icon** and
**Favorite**. The command viewport is 140 UI units tall, up from 85, and its
character counter sits above the field. **New macro** and **Delete** sit on the
left of the footer; **Cancel** and **Save** sit together on the right. Save and
Cancel activate when commands differ from the saved macro. Cancel restores the
saved commands. The footer shows the save state where there is room.

The modern buttons invoke Blizzard's existing save, rename/icon, creation, and
delete-confirmation actions. The originals are transparent and cannot intercept
mouse input while the compact editor is active. Close the window with its
top-right X. Disabling the module restores the stock controls, artwork, parents,
dimensions, and anchors.

## Favorite macros

Select a macro and click **Favorite** beside **Edit name / icon**. Favorites appear
above **Other macros** within the General and Character tabs. Click the Other
macros heading to collapse or expand that section. Click **Unfavorite** to move
a selected favorite back to the other macros.

General macro favorites are shared across all characters. Character macro
favorites and collapsed sections are remembered separately for each character.
The first character loaded with existing General favorites supplies the shared
starting list; an empty alt does not block that migration. Making a new General
favorite also establishes the shared list. Later characters use the shared list,
including any favorites removed from it; their older General choices do not
override it.
Grouping only changes the browser; Blizzard's editor, macro contents, action-bar
references, dragging, and click binding still use the actual macro slots. Opening
the panel or switching tabs starts the browser at the top. Selecting a newly
created macro reveals it even if Other macros was collapsed.

Icon labels share the main action bar's font, outline, shadow, and color, scaled
to the smaller menu buttons. Every label uses the same size and stays within its
icon. Long names truncate on one line; hovering shows the full name. Individual
action-bar fitting and scale overrides do not affect menu labels. Font-setting
changes also update the open macro browser.

Favorite identities follow edits and renames made through EditMacro while the
module is enabled. They also reconcile by name and body after slot changes and
reloads. Duplicate names are matched by body and, when needed, icon. Completely
identical copies have no persistent identifier in Blizzard's macro API; their
favorite marker can move between those equivalent copies after slot changes.
Renames performed while the module is disabled may require favoriting the macro
again.

## Recently used icons

After confirming an icon in **New macro** or **Edit name / icon**, its texture is added
to **Recently used** beneath the normal icon grid. The strip keeps the last 12
unique icons, newest first, across all characters. Click one to select it, then
confirm normally. Canceling does not update history. The question-mark placeholder
is omitted. No searchable icon catalogue or external data is needed.

The strip only appears after there is an icon in history. Existing icons are not
automatically seeded into the history. Icon selection works even when the current
Spells/Items filter does not contain a recent icon.

## Manual verification

- Open `/macro`; favorite macros in both tabs, collapse Other macros, reopen the
  panel, and switch tabs. Check the groups, selection, names, and scrolling.
- Check the compact editor's NineSlice backgrounds and native button states.
  Enter enough command lines to scroll, cancel a draft, and save a different
  draft. Check the character counter and normal rename/icon, New, and Delete dialogs.
- Rename a favorite so its alphabetical position changes, edit its body, create
  a macro before it, then delete a different macro. Check it remains favorited.
- Drag a favorite onto an action bar; verify the correct macro and click binding.
- Confirm an icon, reopen the picker, select it from Recently used, and confirm.
  Cancel a different icon choice and check that it did not enter the history.
- Check picker layout and scrolling at the UI scales you normally use, including
  opening the picker with an item or spell on the cursor.
- Reload and switch characters: General favorites and icon history should be
  shared, while Character favorites remain local. Unfavorite a General macro
  and check that an older character's saved choices do not bring it back.
- Enter and leave combat, then disable/re-enable the module with the panel and
  picker open. Check controls recover and disabling restores the stock layout.
