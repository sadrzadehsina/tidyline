# Reading context evaluation

Run `TIDYLINE_EVALUATE=1 ./Scripts/test.sh` to compare five synthetic cases through the signed-in Codex CLI. The test reuses the selection-only baseline for the repeated sentence. It checks that each response is complete and prints both answers for review. It does not grade the model automatically.

## Observations from January 1, 2027

| Selection | With the selection alone | With the saved article | Words in the meaning, alone → contextual |
| --- | --- | --- | --- |
| They opened it again. | Couldn’t identify the people or object | The curators reopened the gallery after the storm closure | 21 → 17 |
| They opened it again. | Same baseline | Crews let people use the bridge again | 21 → 8 |
| It is the neck of the bottle. | Described part of a literal bottle | Explained how one small oven slows down the bakers | 15 → 26 |
| Its duration fell to three years. | Interpreted duration as elapsed time | Used the author’s definition of bond price sensitivity | 24 → 19 |
| This alone cannot show that it worked. | Said more evidence was needed | Explained why longer sleep among exercisers does not prove a causal link | 12 → 19 |

All five contextual meanings used the relevant evidence and stayed within two sentences. The mean length of the meaning fell from 18.6 to 17.8 words, counting the two readings of the repeated sentence separately. The metaphor and causal argument took more words with context. The causal answer preserved uncertainty but left out the detail that volunteers chose their own group. The bond example used percentages and was harder to read than its main idea.

These are qualitative checks on a small set. Results can vary by run. Length counts exclude the separate example, takeaway and collapsed purpose.

## Installed build checks

Use a test library and copy the app to a stable location before connecting Chrome.

- Enable an article, select two different passages, restart the app and repeat. Check the source, excerpts, right-click action, changed text, refresh and removal.
- Import a text PDF and an EPUB. Check page and chapter labels, repeated passages, definition retrieval and spoiler protection. Ensure that removing the entry leaves the file in place.
- After an update, check Settings for Accessibility access. If the shortcut is denied, use **Show app in Finder**, replace the old Accessibility entry in System Settings, enable the new copy and click **Check again**. Verify that **⌥ E** leaves the selection and clipboard intact.
- Check **Selection only**, **Make it easier**, **Another example**, **Ask**, **Back**, cancellation and the original Polish and Translate shortcuts.
