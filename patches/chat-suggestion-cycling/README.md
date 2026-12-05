# Chat suggestion cycling (patch for the cfx `chat` resource)

A small patch to the stock Cfx.re `chat` resource (`html/App.ts`, `App.vue`,
`Suggestions.ts`, `Suggestions.vue`, `index.css`) so command suggestions behave
like a terminal / IDE autocomplete:

- **Up / Down** cycles through the currently visible suggestions (falls back to chat history when there are none).
- **Tab** fills the input with the top suggestion (Shift/Alt+Tab still switches chat mode).
- **Enter** on a highlighted suggestion fills it in instead of sending, so you can add arguments.
- Suggestion matching is **case-insensitive** and no longer throws on suggestions with no `params`.
- The highlighted row gets an `.active` style.

## Apply

The chat resource is built with webpack/yarn, so apply the patch to the source and rebuild:

```bash
cd resources/[gameplay]/chat
git apply /path/to/chat-suggestions.patch   # paths are relative to chat/
yarn && yarn build
```

The patch was generated against the `chat` resource as it appeared in
`citizenfx/cfx-server-data` just before it was removed from that repo
(commit `e265cb2`), and has been checked to apply cleanly to those files.

## Credit and license

The `chat` resource is by Cfx.re (`citizenfx/cfx-server-data`) and is MIT licensed.
Only the diff of my changes is included here, not the upstream source. The patch
itself is released under the MIT license of this repo; upstream copyright stays with its authors.
