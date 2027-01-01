<p align="center">
  <img src="Assets/Tidyline.svg" alt="" width="96" height="96">
</p>
<h1 align="center">Tidyline</h1>
<p align="center">
  Polish drafts, translate selections and understand difficult passages on your Mac.
</p>
<p align="center">
  <a href="#get-started">Get started</a> ·
  <a href="#personal-knowledge-search">Search your library</a> ·
  <a href="#connect-google-chrome">Connect Chrome</a> ·
  <a href="#use-a-selection-in-another-mac-app">Keyboard shortcuts</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/shortcuts.png">
    <img src="docs/shortcuts.gif" width="880" alt="Select text in another app. Option–Space polishes a draft in place. Option–T shows an English translation and Option–E explains a passage, both in separate windows.">
  </picture>
  <br>
  <sub>To try these examples, choose <strong>Option</strong> in <a href="#use-a-selection-in-another-mac-app">shortcut settings</a>.</sub>
</p>

## Polish a message

Paste your draft, add an optional instruction like “Keep it friendly and short,” and press **⌘ Return**. Press it again to copy the revised message. Up to three grammar notes explain the changes in simple English.

<p>
<img src="docs/draft.png" width="48%" alt="Draft with a custom editing prompt">
<img src="docs/result.png" width="48%" alt="Polished message with two grammar notes">
</p>

[Read the design book](output/pdf/Tidyline-Design-Book.pdf) · [See dark mode](docs/dark.png)

## Explain a passage

Paste a passage into the editor and click **Explain**. The optional prompt can point out what you find hard, such as “What does marginal mean here?” You can also select text in another app and press **⌥ E** with the Option shortcut set enabled. Both open a separate reader and leave the source alone.

The reader shows a plain English version, one everyday example and the main idea. Click **Original text** to compare. Choose **Make it easier** for simpler wording or **Another example** to swap just the example. Type a question and press Return. Each new answer takes the place of the previous one. **Back** returns to the explanation. Esc cancels a pending request or closes the reader when idle.

<p>
<img src="docs/explain.png" width="48%" alt="A passage about diminishing returns explained with a small kitchen example">
<img src="docs/explain-dark.png" width="48%" alt="Explain in dark mode">
</p>

### Read with context

Open **Reading Library** from the **T** in the Mac menu bar or from the source at the top of the reader. Choose **Import** to paste an article or select a text-based PDF or an unprotected EPUB. Importing and indexing use no AI. Keep reading in your preferred app and press **⌥ E** on a selection. Pasting a selection into the editor and clicking **Explain** also works.

Tidyline looks for the selected words in the enabled source. When the document identity is unavailable or the passage appears more than once, choose the source and location in the reader or use **Selection only**. If the source has changed, refresh it. The reader can also use nearby text from a supported, enabled read-only document in Chrome or Preview when the saved words no longer match.

Click the source to inspect excerpts, choose **Change source → Paste Nearby Text…** for one session, or regenerate with **Use selection only**. Follow-ups keep the source. When supported by the text, expand **Why the author mentions this** for a short explanation of the passage’s purpose.

Books use only text before the selection by default. Select a book in the library and turn on **Use entire book** to allow later excerpts. Page and chapter labels depend on the document. Scans without text and protected books are unsupported.

Filter the library by title, author or location. Select a source to disable it, refresh it or remove it. Refreshing a book reads the original file at its saved path. **Clear Reading Library** removes all saved sources and preferences. Neither removal action changes your original files.

## Save a highlight

You can keep a single passage without importing the article. Select text in another app and press **⌥ S** to save it directly on your Mac without calling Codex. Or click **Save to Library** in the Explain or Translate reader to keep the original and its explanation or translation. Follow-up questions, answers and nearby text stay out of the highlight. Reading and translating alone never save a highlight.

Open **Reading Library → Highlights**, select an entry and choose **View highlight** to read it. Each highlight has its own date and, when available, the page title and web address. Removing an article leaves separately saved highlights in place. Disable a highlight to exclude it from search, or remove it to delete it from the library and index.

## Personal Knowledge Search

Click the magnifying glass in Tidyline, press **⌘ K** in the app, or use **⌥ F** from another app with Option shortcuts enabled. You can also choose **Ask Library** in Reading Library.

1. Type a keyword or a question such as “What did I save last week about AI agents?” Matching excerpts appear locally as you type. Search matches words in the text, title or author. Try words from the source if you get no matches.
2. Filter by source type and save date. **Auto** recognizes today, yesterday, last week, last month and the last 30 days. Dates refer to the most recent import or refresh. Only enabled sources are included. Books require **Use entire book** because a library search has no reading position to protect against spoilers.
3. Press Return or **Ask** to send the question and up to ten matching excerpts to Codex. Click a numbered citation to jump to the supporting text. **Open** goes to the original page or book when available. Check the passages before relying on an answer.

Search spans sources only here. Explain still uses one source at a time. Closing the search window clears the question and answer.

<p align="center">
  <img src="docs/knowledge.png" width="660" alt="An answer about extra cooks cites an article and a saved highlight, with both excerpts shown below.">
</p>

## Connect Google Chrome

1. Build the app, put it in its usual location and open that copy. Keep it running.
2. In Tidyline **Settings** (⌘ ,), click **Connect Chrome**. Repeat this step if you move the app. It registers the bundled helper only for the Tidyline extension.
3. In Chrome, open `chrome://extensions`, enable **Developer mode**, click **Load unpacked** and select `dist/Tidyline Chrome`. Keep that folder in place. After rebuilding, click **Reload** on the extension.
4. Open an article, click the violet **Tidyline** icon and choose **Use this article as context**. Once ready, select a passage and press **⌥ E**. For a selection Chrome doesn’t expose through Accessibility, right-click and choose **Explain with Tidyline**. This action works even with global shortcuts off.
5. Reopening the same saved URL reuses the article. Use **Refresh article** in the extension to replace a changed copy, or **Remove saved context** to forget it. Refresh from the library opens the article in Chrome for this step.

The extension reads a page only on user action. It sends data through a local helper and has no AI credentials, history permission or background page monitor. If Chrome blocks extraction, use **Import → Paste Article…** instead.

## Translate into English

Select text in another app and press **⌥ T**. A separate window opens with the English translation. Click the original’s heading to compare the two, then choose **Done** or press Esc to return. The shortcut leaves the source unchanged, even in an editable draft. It sends only the selected text and uses no reading context.

For web pages and messages in Telegram, WhatsApp and Teams, select the words themselves. Keep them selected until the translation window opens. When Accessibility cannot read the selection, Tidyline tries Copy twice and checks that both copies match. If an app blocks copying, paste the text into the editor instead.

To translate in the editor, paste a French or Italian message. Tidyline detects the language on your Mac and changes **Polish** to **Translate**. Add a prompt like “Keep it casual” if you like. Press **⌘ Return** to translate, then press again to copy just the English. Click the original’s heading to hide or show it.

For short or mixed-language messages, click the language or word count at the bottom left. Choose **French → English**, **Italian → English**, **Polish original**, or **Detect automatically**. Starting a new message resets the choice. English and uncertain inputs default to Polish.

<p>
<img src="docs/translate.png" width="48%" alt="Detected French with Translate ready">
<img src="docs/translation-dark.png" width="48%" alt="English result with collapsible French original in dark mode">
</p>

## Get started

1. On macOS 14 or newer, build with Swift 6 using Xcode or the Command Line Tools, plus Node.js 24 and npm for the Chrome extension.
   ```sh
   ./Scripts/build.sh
   open dist/Tidyline.app
   ```
2. Click **Try an example** to explore offline. Choose **Edit original** to see the input and prompt behind the example.
3. For your own messages, use the [Codex CLI](https://developers.openai.com/codex/cli/) signed in with ChatGPT. If needed, run `codex login` in Terminal and choose ChatGPT. Open Settings with **⌘ ,** to confirm the connection. No OpenAI API key is required.

The build script creates a locally signed app for this Mac. You can copy it into your Applications folder. Tidyline looks for Codex in `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, and the Codex app bundle. Tested with Codex CLI 0.180.0.

## Use a selection in another Mac app

Open **Settings** (⌘ ,), choose **Option** under **Shortcut set**, then click **Allow Accessibility…**. Turn on Tidyline in **System Settings → Privacy & Security → Accessibility**. Keep Tidyline running. Closing its editor leaves the **T** in the menu bar. Use that menu to reopen the editor or quit.

**Already enabled after an update?** A locally signed build can have a different identity from the previous one. Click **Show app in Finder** in Tidyline Settings. In the Accessibility list, select Tidyline, click **−**, then drag the app from Finder into the list and enable it. Click **Check again** in Tidyline Settings and look for **Accessibility allowed**. If needed, quit and reopen that same copy.

Select a passage to explain or part of a draft to edit, then use one of these shortcuts.

| Keys | Action |
| --- | --- |
| ⌥ Space | Polish the selection in its original language and replace it |
| ⇧ ⌥ Space | Open a separate Tidyline draft for review without sending anything to Codex |
| ⌥ T | Read the English translation in a separate window |
| ⌥ E | Explain the selection in a read-only window |
| ⌥ S | Save the selection as a local highlight without using AI |
| ⌥ F | Open Personal Knowledge Search without reading the selection |
| Esc | Cancel a pending edit |

New installations start with shortcuts off. Choose **Control + Option** or **Command + Option** to change the modifier keys if another app uses these combinations. These shortcuts take over the corresponding keys while enabled, including Option-based special characters.

For Translate and Explain, keep the text selected until the reader opens. For in-place edits, keep the draft selected until the progress indicator disappears. Clicking or typing during processing cancels the edit. Tidyline checks the app, window, field and selection again before editing. It never presses Send. Review changes yourself, especially if your selection includes formatting or mentions. Replacement uses plain text.

Support depends on the editor. Editing requires an accessible text field. Translate and Explain also accept supported read-only views. Tidyline skips secure fields. Where direct selection access is limited it can use Copy and Paste, temporarily changing the system clipboard. It restores readable clipboard formats unless a newer copy intervenes. Clipboard managers may capture temporary copies. If the editor does not expose a usable selection, use the regular Tidyline window.

### Codex in Herdr and iTerm2

In the default local Herdr session, drag over any part of the editable Codex prompt. Release the mouse and press **⌥ Space** within 15 seconds. Leave the selection highlighted while Tidyline works. You can select repeated words, wrapped lines, several paragraphs or text that extends beyond the visible prompt. The shortcut leaves the edited draft unsent. Translate and review use the same selection.

With shortcuts enabled, Tidyline tracks the clipboard change count while iTerm2 is active. When you use a shortcut in the terminal, it checks Herdr’s local socket for the focused pane, foreground process and visible selection highlighting. It compares the visible part of the selection with the recent copy. Only the selected text goes to Codex for editing. Tidyline checks the highlight again and pastes directly over it, leaving the clipboard alone.

This requires Codex’s mouse selection and copy on release, plus Herdr’s default local socket. Use the regular Tidyline editor for read-only transcript text, named or remote sessions, or if Codex shows only a collapsed paste label. A label does not contain the original text.

## Editor shortcuts

| Keys | Action |
| --- | --- |
| ⌘ V | Paste into the focused field |
| ⌘ Return | Polish, translate, or copy the result |
| ⌘ [ | Return to the original text and prompt |
| ⇧ ⌘ Return | Clear both fields and start fresh |
| ⌘ , | Check your Codex sign-in |
| Esc | Cancel a pending request or close Settings |

## What leaves your Mac

Tidyline reads the clipboard when you paste or when a shortcut needs the clipboard fallback. Choosing Polish or Translate sends the selected text or editor draft and any prompt to Codex through standard input. Explain sends the passage and optional prompt. When context is attached, it also sends the source title, heading, passage location and relevant excerpts (up to about 1,500 additional words, including the full article when short). You can inspect these in the reader. Saving a source stores its extracted text, identity (including its URL or file path), metadata and preferences in `~/Library/Application Support/Tidyline/Reading.sqlite` until removed. The library stays local and does not copy original books. Follow-ups include the visible explanation or answer, relevant question and, when requesting another example, up to three recent examples. Closing the reader discards the session. Explicitly saved highlights persist in the local library. Personal Knowledge Search sends the question, excerpt text, titles, save dates and passage labels only when you ask. It omits stored file paths and URLs from the request metadata. Each request uses your [ChatGPT sign-in and Codex allowance](https://developers.openai.com/codex/auth/). Tidyline runs [codex exec](https://developers.openai.com/codex/noninteractive/) in a temporary directory with an ephemeral session, read-only sandbox, web search off, and shell tools, apps, plugins and hooks disabled. Codex manages authentication. Tidyline keeps no automatic message history and never sends messages to your recipients. Review names, facts and tone before sending.

## Development

The default build uses ad hoc signing. If you have an Apple code signing identity, set `TIDYLINE_SIGNING_IDENTITY` to its name or fingerprint when running `./Scripts/build.sh`. Use the same identity across builds to help macOS recognize updates.

Run `./Scripts/test.sh` for offline Swift tests, including extraction, indexing, context, native messaging, selection and clipboard tests. Run `cd Chrome && npm ci && npm test` for the unpacked extension tests. To compare selection-only and contextual answers with synthetic passages, run `TIDYLINE_EVALUATE=1 ./Scripts/test.sh` from the repository root. This optional evaluation uses the signed-in Codex allowance. See [the reading evaluation](docs/reading-evaluation.md). The script locates Swift Testing when using standalone Apple Command Line Tools. To render the design examples from the SwiftUI views, run `swift run Tidyline --design-book` in a graphical Mac session. Screens are written under `tmp/pdfs/`.

## Small ideas for later

- Save a single favorite prompt, such as “Use plain English and keep my tone.”
