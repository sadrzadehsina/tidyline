import { build } from "esbuild"
import { cp, mkdir } from "node:fs/promises"

const outdir = "../dist/Tidyline Chrome"
await mkdir(outdir, { recursive: true })
await build({ entryPoints: ["popup.ts", "worker.ts"], bundle: true, outdir })
await build({ entryPoints: ["article.ts"], bundle: true, outdir, globalName: "Tidyline",
  footer: { js: "Tidyline.extract(document);" } })
for (const path of ["manifest.json", "popup.html", "node_modules/@mozilla/readability/LICENSE.md"]) {
  await cp(path, outdir + "/" + path.split("/").pop())
}
