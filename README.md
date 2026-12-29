# Tidyline

A tiny native Mac app for polishing everyday messages. Paste your draft, add an optional instruction like “Keep it friendly and short,” and press **⌘ Return**. Press it again to copy the revised message. Up to three grammar notes explain the changes in simple English.

<p>
<img src="docs/draft.png" width="48%" alt="Draft with a custom editing prompt">
<img src="docs/result.png" width="48%" alt="Polished message with two grammar notes">
</p>

[Read the design book](output/pdf/Tidyline-Design-Book.pdf) · [See dark mode](docs/dark.png)

## Get started

1. On macOS 14 or newer, build with Swift 6 using Xcode or the Command Line Tools.
   ```sh
   ./Scripts/build.sh
   open dist/Tidyline.app
   ```
2. Click **Try an example** to explore offline. Choose **Edit original** to see the input and prompt behind the example.
3. For your own messages, open Settings with **⌘ ,** and paste a [personal OpenAI API key](https://platform.openai.com/api-keys). Save it, then choose **Polish**. [API usage is billed separately from ChatGPT](https://help.openai.com/en/articles/9039756-managing-billing-for-chatgpt-and-the-api-platform).

The build script creates a locally signed app for this Mac. You can copy it into your Applications folder. It has no third-party runtime dependencies.

## Shortcuts

| Keys | Action |
| --- | --- |
| ⌘ V | Paste into the focused field |
| ⌘ Return | Polish a draft or copy the result |
| ⌘ [ | Return to the original text and prompt |
| ⇧ ⌘ Return | Clear both fields and start fresh |
| ⌘ , | Manage your key |
| Esc | Cancel a pending request or close Settings |

## What leaves your Mac

Tidyline reads the clipboard when you paste. Choosing Polish sends the current draft and prompt directly to the [OpenAI Responses API](https://developers.openai.com/api/docs/guides/structured-outputs) using [GPT-5.4 mini](https://developers.openai.com/api/docs/models/gpt-5.4-mini) with `store: false`. It keeps the key in macOS Keychain and saves no message history. [OpenAI’s API data policies](https://developers.openai.com/api/docs/guides/your-data) apply. Review names, facts and tone before sending. Tidyline never sends a message to a recipient.

## Development

Run `./Scripts/test.sh` for offline request and response tests. The script locates Swift Testing when using standalone Apple Command Line Tools. To render the design examples from the SwiftUI views, run `swift run Tidyline --design-book` in a graphical Mac session. Screens are written under `tmp/pdfs/`.

## Small ideas for later

- Save a single favorite prompt, such as “Use plain English and keep my tone.”
- Add an optional Mac shortcut to open Tidyline with selected text for review.
