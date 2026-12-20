# Atelier control and empty-state conventions

Shared controls retain graphite surfaces, amber selection/focus, semantic
green/red statuses and green keyboard hints. No authentication window or
machine-specific policy is changed by this desktop consistency pass.

- Register a panel in `PanelRegistry.js` and add its component to `MenuWindow.pages`.
  The registry defaults to a 420px edge panel. Override `width` or `centered`
  there. Use `title` when the accessible title differs from the launcher name.
- `AdaptivePanel` sizes a menu card from its contents. `MenuWindow` caps the
  whole card to the available screen.
- `PanelList` clips and scrolls vertical lists. Set `maximumHeight` for the
  populated list and `emptyHeight` for its empty state. Set `rowHeight` once
  for fixed rows. Leave it at zero for variable-height delegates such as chat
  messages. `minimumHeight` reserves room for short results.
- `PanelRow` handles arrow navigation, keyboard focus and Enter for fixed-height
  results. Put the action in `onClicked`. Keep selection policy in the panel:
  network selection means connected, while Clipboard follows the inspected item.
  `SessionRow` shares the two-line presentation of Work sessions and Ask history.
  Only explicit selection can reassign a Work draft.
- `DetailsButton` exposes `expanded` and announces the toggle state. Set
  `label` without a glyph and `hintShortcut` for an optional keyboard shortcut.
  For lazy details, bind the loader's `active` to `expanded` and its `visible`
  to `active` so collapsed content releases its layout space.
- `MenuWindow` reserves space below the scrolling content for errors and
  progress. Panels can expose a `progress` string for amber activity text.
  `shell.message` takes precedence and displays an error in red.
- `PanelHeader` places Back before the title. Set `refreshLabel` to enable
  refresh and Alt+R. While `busy`, the refresh button stays the same size
  and shows an amber activity line, static with reduced motion.
- `InfoButton` shows `detail` on hover or keyboard focus. Set `panel` to
  the owning `AdaptivePanel`. Show the same text inline with `HintText`
  when selected. Enter or click pins one explanation, Escape dismisses it.
- `DetailRow` pairs a wrapping label with a selectable plain-text value.
  Use `Theme` text sizes and the `Icons` glyphs for shared desktop controls.
- `ActionButton.primary` highlights an available action. `selected` marks
  an existing choice even when it cannot be selected again. Set `disabledHint`
  to explain an unavailable action without enabling it or adding a tab stop.
- Buttons and list rows use a one-pixel amber keyboard focus ring. Search,
  dropdown and multiline input fields keep their neutral one-pixel border and
  turn it amber only for keyboard focus. Mouse focus alone does not add amber.
  Selection remains distinct from focus.
- Dropdowns use the shared graphite popup and option rows, with accessible
  option names and explicit selection state. **Alt+Down** opens a focused
  dropdown. Arrows highlight; Enter selects. Escape closes the dropdown without
  closing its panel. Tab or Shift+Tab closes it and returns focus to the selector;
  the next Tab traverses the panel. Panel shortcuts do not steal those keys
  while a dropdown is open.
- Multiline editors use Tab/Shift+Tab to traverse the active panel. Enter still
  inserts a newline. AI submission remains Ctrl+Enter, never focus or selection.
- Empty lists use a shared named title and explanatory detail, with wrapping
  plain text. Missing services, disabled radios, searches with no matches and
  genuinely empty histories are separate states. Discovery remains an explicit
  Scan/Rescan/Find action.
- Setup and health statuses share **OK**, **Needs attention**, **Unverified**,
  **Stale** and **Not applicable** labels. Unknown checks do not become green
  because no exception was shown.

The shared states cover the launcher, network/Bluetooth, audio devices, media,
tray menus, notifications, clipboard and sharing panels. Clipboard payloads
remain in their private service; changing the preview's editor styling does not
copy, publish or persist contents.

Rendered control tests exercise focus reasons, dropdown selection/cancellation,
Tab/Shift+Tab and accessible empty-state text at 1×, 1.5× and 2×. Native
Wayland checks remain separate for placement, focus scrolling and screen-reader
qualification.
