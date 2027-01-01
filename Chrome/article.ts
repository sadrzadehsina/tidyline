import { Readability } from "@mozilla/readability"

export function extract(page: Document) {
  const copy = page.cloneNode(true) as Document
  copy.querySelectorAll("nav,aside,form,input,textarea,button,[contenteditable],[role=navigation],[role=complementary],.comments,#comments,.advertisement")
    .forEach(node => node.remove())
  const parsed = new Readability(copy, { serializer: element => element }).parse()
  if (!parsed?.content) return null
  const body = parsed.content as unknown as HTMLElement
  const sections: {heading: string, location: string, paragraphs: string[]}[] = []
  let heading = ""
  let paragraphs: string[] = []
  const finish = () => {
    if (paragraphs.length) sections.push({ heading, location: "", paragraphs })
    paragraphs = []
  }
  for (const node of body.querySelectorAll("h1,h2,h3,h4,h5,h6,p,blockquote,li,pre,figcaption")) {
    if (node.querySelector("p,blockquote,li,pre")) continue
    const text = node.textContent?.trim().replace(/\s+/g, " ")
    if (!text) continue
    if (/^H[1-6]$/.test(node.tagName)) {
      finish()
      heading = text
    } else paragraphs.push(text)
  }
  finish()
  return sections.length ? {
    url: page.URL, title: parsed.title || page.title || page.location.hostname,
    author: parsed.byline || "", sections
  } : null
}
