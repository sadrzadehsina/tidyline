import { send } from "./native"

chrome.runtime.onInstalled.addListener(() => {
  chrome.contextMenus.create({ id: "explain", title: "Explain with Tidyline",
    contexts: ["selection"], documentUrlPatterns: ["https://*/*", "http://*/*"] })
})

chrome.contextMenus.onClicked.addListener(async (info, tab) => {
  const url = info.frameUrl || info.pageUrl
  if (info.menuItemId !== "explain" || info.editable || !info.selectionText || !url) return
  const tabId = tab?.id
  try {
    await send("explain", url, { selection: info.selectionText, title: info.frameUrl ? undefined : tab?.title })
    await chrome.action.setBadgeText({ tabId, text: "" })
  } catch {
    await chrome.action.setBadgeText({ tabId, text: "!" })
    await chrome.action.setTitle({ tabId, title: "Open Tidyline and check Connect Chrome in Settings." })
  }
})
