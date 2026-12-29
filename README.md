# Tidyline

A tiny native Mac app for polishing messages and translating French or Italian into English. Paste your draft, add an optional instruction like “Keep it friendly and short,” and press **⌘ Return**. Press it again to copy the revised message. Up to three grammar notes explain the changes in simple English.

<p>
<img src="docs/draft.png" width="48%" alt="Draft with a custom editing prompt">
<img src="docs/result.png" width="48%" alt="Polished message with two grammar notes">
</p>

[Read the design book](output/pdf/Tidyline-Design-Book.pdf) · [See dark mode](docs/dark.png)

## Translate into English

Paste a French or Italian message. Tidyline detects the language on your Mac and changes **Polish** to **Translate**. Add a prompt like “Keep it casual” if you like. Press **⌘ Return** to translate, then press again to copy just the English. Click the original’s heading to hide or show it.

For short or mixed-language messages, click the language or word count at the bottom left. Choose **French → English**, **Italian → English**, **Polish original**, or **Detect automatically**. Starting a new message resets the choice. English and uncertain inputs default to Polish.

<p>
<img src="docs/translate.png" width="48%" alt="Detected French with Translate ready">
<img src="docs/translation-dark.png" width="48%" alt="English result with collapsible French original in dark mode">
</p>

## Get started

1. On macOS 14 or newer, build with Swift 6 using Xcode or the Command Line Tools.
   ```sh
   ./Scripts/build.sh
   open dist/Tidyline.app
   ```
2. Click **Try an example** to explore offline. Choose **Edit original** to see the input and prompt behind the example.
3. For your own messages, use the [Codex CLI](https://developers.openai.com/codex/cli/) signed in with ChatGPT. If needed, run `codex login` in Terminal and choose ChatGPT. Open Settings with **⌘ ,** to confirm the connection. No OpenAI API key is required.

The build script creates a locally signed app for this Mac. You can copy it into your Applications folder. Tidyline looks for Codex in `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, and the Codex app bundle. Tested with Codex CLI 0.180.0.

## Shortcuts

| Keys | Action |
| --- | --- |
| ⌘ V | Paste into the focused field |
| ⌘ Return | Polish, translate, or copy the result |
| ⌘ [ | Return to the original text and prompt |
| ⇧ ⌘ Return | Clear both fields and start fresh |
| ⌘ , | Check your Codex sign-in |
| Esc | Cancel a pending request or close Settings |

## What leaves your Mac

Tidyline reads the clipboard when you paste. Choosing Polish or Translate sends the draft and prompt to Codex through standard input. Each edit uses your [ChatGPT sign-in and Codex allowance](https://developers.openai.com/codex/auth/). Tidyline runs [codex exec](https://developers.openai.com/codex/noninteractive/) in a temporary directory with an ephemeral session, read-only sandbox, web search off, and shell tools, apps, plugins and hooks disabled. Codex manages authentication. Tidyline stores no message history and never sends messages to your recipients. Review names, facts and tone before sending.

## Development

Run `./Scripts/test.sh` for offline request and response tests. The script locates Swift Testing when using standalone Apple Command Line Tools. To render the design examples from the SwiftUI views, run `swift run Tidyline --design-book` in a graphical Mac session. Screens are written under `tmp/pdfs/`.

## Small ideas for later

- Save a single favorite prompt, such as “Use plain English and keep my tone.”
- Add an optional Mac shortcut to open Tidyline with selected text for review.
