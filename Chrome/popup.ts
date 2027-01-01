import { send } from "./native"
import type { extract } from "./article"

const status = document.querySelector("p")!
const save = document.querySelector<HTMLButtonElement>("#save")!
const remove = document.querySelector<HTMLButtonElement>("#remove")!

async function update(action: "status" | "save" | "remove") {
  save.disabled = remove.disabled = true
  try {
    const [tab] = await chrome.tabs.query({ active: true, currentWindow: true })
    if (!tab.id || !tab.url || !/^https?:/.test(tab.url)) throw Error("Open a web article in Chrome.")
    let fields = {}
    if (action === "save") {
      status.textContent = "Reading this article…"
      const [injection] = await chrome.scripting.executeScript({
        target: { tabId: tab.id }, files: ["article.js"]
      })
      const article = injection?.result as ReturnType<typeof extract>
      if (!article || article.url !== tab.url) throw Error("Couldn’t extract this page. Paste the article in Reading Library.")
      fields = article
    }
    const result = await send(action, tab.url, fields)
    status.textContent = result.enabled ? "Context is ready. Select text and press ⌥ E or right-click to explain."
      : "Save on this Mac. Explain sends relevant excerpts to Codex."
    save.textContent = result.enabled ? "Refresh article" : "Use this article as context"
    save.hidden = false
    remove.hidden = !result.saved
  } catch (error) {
    status.textContent = error instanceof Error ? error.message : "Couldn’t reach Tidyline."
  } finally { save.disabled = remove.disabled = false }
}
save.onclick = () => update("save")
remove.onclick = () => update("remove")
void update("status")
