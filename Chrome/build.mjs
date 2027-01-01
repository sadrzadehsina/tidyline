import { build } from "esbuild"
import { Resvg } from "@resvg/resvg-js"
import { cp, mkdir, readFile, writeFile } from "node:fs/promises"

const outdir = "../dist/Tidyline Chrome"
await mkdir(outdir + "/icons", { recursive: true })
const logo = await readFile("../Assets/Tidyline.svg")
const manifest = JSON.parse(await readFile("manifest.json", "utf8"))
for (const [size, file] of Object.entries({ ...manifest.icons, ...manifest.action.default_icon })) {
  const icon = new Resvg(logo, { fitTo: { mode: "width", value: Number(size) } })
  await writeFile(outdir + "/" + file, icon.render().asPng())
}
await build({ entryPoints: ["popup.ts", "worker.ts"], bundle: true, outdir })
await build({ entryPoints: ["article.ts"], bundle: true, outdir, globalName: "Tidyline",
  footer: { js: "Tidyline.extract(document);" } })
for (const path of ["manifest.json", "popup.html", "node_modules/@mozilla/readability/LICENSE.md"]) {
  await cp(path, outdir + "/" + path.split("/").pop())
}
