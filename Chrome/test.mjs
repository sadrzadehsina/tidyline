import test from "node:test"
import assert from "node:assert/strict"
import { createHash } from "node:crypto"
import { readFileSync } from "node:fs"
import { runInNewContext } from "node:vm"
import { JSDOM } from "jsdom"

const bytes = file => readFileSync("../dist/Tidyline Chrome/" + file)
const read = file => bytes(file).toString("utf8")
const url = "https://example.org/article"

test("the extension and toolbar ship correctly sized PNG icons", () => {
  const { icons, action } = JSON.parse(read("manifest.json"))
  for (const sizes of [icons, action.default_icon]) {
    assert.ok(sizes[16] && sizes[32])
    for (const [size, file] of Object.entries(sizes)) {
      const png = bytes(file)
      assert.equal(png.toString("hex", 0, 8), "89504e470d0a1a0a")
      assert.equal(png.readUInt32BE(16), Number(size))
      assert.equal(png.readUInt32BE(20), Number(size))
    }
  }
})

test("unpacked key matches the restricted native host", () => {
  const manifest = JSON.parse(read("manifest.json"))
  const id = createHash("sha256").update(Buffer.from(manifest.key, "base64")).digest("hex").slice(0, 32)
    .replace(/./g, c => String.fromCharCode(parseInt(c, 16) + 97))
  assert.ok(readFileSync("../Sources/ReadingBridge/Bridge.swift", "utf8").includes("chrome-extension://" + id + "/"))
  assert.deepEqual(manifest.permissions, ["activeTab", "scripting", "contextMenus", "nativeMessaging"])
  assert.equal(manifest.content_scripts, undefined)
  assert.equal(manifest.host_permissions, undefined)
})

test("Readability on a clone preserves sections, paragraph order and author", () => {
  const paragraph = "It was a long winter, with ice and heavy snow. ".repeat(10)
  const dom = new JSDOM('<title>A long winter in the hills</title><meta name="author" content="Jo">' +
    '<nav>Private navigation</nav><main><article><p>First. ' + paragraph + '</p><h2>Spring</h2><p>Second. ' +
    paragraph + '</p><p>Third.</p></article><aside>Private sidebar</aside><div class="comments">Private comments</div>' +
    '<div contenteditable>Private draft</div></main>', { url, runScripts: "outside-only" })
  const before = dom.serialize()
  const article = dom.window.eval(read("article.js"))
  assert.equal(article.url, url)
  assert.equal(article.author, "Jo")
  assert.equal(article.title, "A long winter in the hills")
  assert.equal(article.sections[1].heading, "Spring")
  assert.deepEqual(Array.from(article.sections.flatMap(s => s.paragraphs), p => p.split(".")[0]), ["First", "Second", "Third"])
  assert.ok(!JSON.stringify(article).includes("Private"))
  assert.equal(dom.serialize(), before)
})

test("right click supplies URL and selection only on non-editable pages", async () => {
  const calls = []
  let clicked
  const chrome = {
    runtime: { onInstalled: { addListener() {} }, sendNativeMessage: async (...args) => { calls.push(args); return {} } },
    action: { setBadgeText() {} },
    contextMenus: { onClicked: { addListener(handler) { clicked = handler } } }
  }
  runInNewContext(read("worker.js"), { chrome })
  const info = { menuItemId: "explain", pageUrl: url, selectionText: "This sentence." }
  await clicked({ ...info, editable: true })
  await clicked(info, { title: "Test page" })
  assert.deepEqual(JSON.parse(JSON.stringify(calls)), [["com.sadrzadehsina.tidyline",
    { action: "explain", url, selection: info.selectionText, title: "Test page" }]])
})

test("popup extracts on click, refreshes the same URL and removes it", async () => {
  const { window } = new JSDOM(read("popup.html"), { runScripts: "outside-only" })
  const actions = []
  let extractions = 0
  window.chrome = {
    tabs: { query: async () => [{ id: 17, url }] },
    runtime: { sendNativeMessage: async (_, message) => {
      actions.push(message.action)
      const saved = message.action === "save"
      if (saved) assert.equal(message.sections[0].paragraphs[0], "Article")
      return { enabled: saved, saved }
    } },
    scripting: { executeScript: async ({ target, files }) => {
      assert.equal(target.tabId, 17)
      assert.equal(files[0], "article.js")
      extractions++
      return [{ result: { title: "Test", url, sections: [{ paragraphs: ["Article"] }] } }]
    } }
  }
  window.eval(read("popup.js"))
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(extractions, 0)
  const save = window.document.querySelector("#save")
  const remove = window.document.querySelector("#remove")
  assert.equal(save.hidden, false)
  assert.equal(remove.hidden, true)
  await save.onclick()
  assert.equal(save.textContent, "Refresh article")
  await save.onclick()
  assert.equal(remove.hidden, false)
  await remove.onclick()
  assert.equal(remove.hidden, true)
  assert.deepEqual(actions, ["status", "save", "save", "remove"])
})
