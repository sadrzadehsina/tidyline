type Reply = { enabled: boolean, saved: boolean, error?: string }

export async function send(action: string, url: string, fields: object = {}): Promise<Reply> {
  const reply: Reply = await chrome.runtime.sendNativeMessage("com.sadrzadehsina.tidyline",
    { action, url, ...fields }).catch(() => {
      throw Error("Open Tidyline, then choose Connect Chrome in Settings.")
    })
  if (reply.error) throw Error(reply.error)
  return reply
}
