// Headless tooling for the Luau sources.
//   node luau.mjs test   - runs every tests/*.spec.luau against src/shared
//   node luau.mjs check  - strict type check of src/ with Roblox API definitions
// String requires ("./Track") resolve relative to the requiring file, like Roblox.
// Instance requires of ReplicatedStorage.Shared.X are mapped to src/shared/X for the check.
import { readFileSync, existsSync, readdirSync, mkdirSync, writeFileSync, statSync } from "node:fs";
import { dirname, join, resolve, relative } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const rel = (p) => relative(root, p).replaceAll("\\", "/");

function resolveSpec(spec, fromFile) {
  let base;
  if (spec.startsWith("@shared/")) base = join(root, "src/shared", spec.slice(8));
  else if (spec.startsWith("./") || spec.startsWith("../")) base = join(dirname(join(root, fromFile)), spec);
  else return null;
  for (const c of [base + ".luau", base + ".lua", join(base, "init.luau")]) {
    if (existsSync(c)) return rel(c);
  }
  return null;
}

function walk(dir, pred, out = []) {
  for (const e of readdirSync(dir)) {
    const p = join(dir, e);
    if (statSync(p).isDirectory()) walk(p, pred, out);
    else if (pred(p)) out.push(p);
  }
  return out;
}

async function test() {
  const { Lua } = await import("@luau-rs/luau");
  const specs = walk(join(root, "tests"), (p) => p.endsWith(".spec.luau"));
  let failed = 0;
  for (const spec of specs) {
    const lua = await Lua.create({
      resolveModule: (s, ctx) => {
        const r = resolveSpec(s, ctx.from);
        return r ? { name: r, source: readFileSync(join(root, r), "utf8") } : null;
      },
    });
    lua.addEventListener?.("print", (e) => console.log(e.text));
    const name = rel(spec);
    try {
      await lua.executeAsync(readFileSync(spec, "utf8"), { name });
      console.log(`PASS ${name}`);
    } catch (err) {
      failed++;
      console.log(`FAIL ${name}\n${err?.message ?? err}`);
    }
  }
  if (failed) process.exit(1);
}

async function definitions() {
  const cache = join(root, "tools/.cache/globalTypes.d.luau");
  if (!existsSync(cache)) {
    const url = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau";
    const res = await fetch(url);
    if (!res.ok) throw new Error(`could not download Roblox definitions: ${res.status}`);
    mkdirSync(dirname(cache), { recursive: true });
    writeFileSync(cache, await res.text());
  }
  // The wasm analyzer hits its complexity limit on the giant Enum table type, so
  // Enum.* is typed as any here. Everything else in the Roblox API is checked.
  return readFileSync(cache, "utf8").replace(/^declare Enum: ENUM_LIST$/m, "declare Enum: any");
}

// Studio and luau-lsp type GetService/Instance.new from their string argument; this
// analyzer can't, so add the equivalent casts. Also map instance requires to files.
function loadForCheck(file) {
  return readFileSync(join(root, file), "utf8")
    .replace(/require\(ReplicatedStorage\.Shared\.([\w.]+)\)/g, (_, p) => `require("@shared/${p.replaceAll(".", "/")}")`)
    .replace(/game:GetService\("(\w+)"\)/g, (m, c) => `(${m} :: ${c})`)
    .replace(/Instance\.new\("(\w+)"\)/g, (m, c) => `(${m} :: ${c})`);
}

async function check() {
  const { Analysis } = await import("@luau-rs/luau/analysis");
  const analysis = await Analysis.create({ mode: "strict", lint: true });
  analysis.addDefinition("@roblox", await definitions());
  const files = walk(join(root, "src"), (p) => p.endsWith(".luau")).map(rel);
  const loaded = new Set();
  const load = (f) => {
    if (loaded.has(f)) return;
    loaded.add(f);
    const src = loadForCheck(f);
    const kind = /\.(server|client)\.luau$/.test(f) ? "script" : "module";
    analysis.setModule(f, src, kind);
  };
  files.forEach(load);
  // Rewrite requires to resolved module names so the analyzer can link them.
  for (const f of files) {
    const src = loadForCheck(f).replace(/require\("([^"]+)"\)/g, (m, s) => {
      const r = resolveSpec(s, f);
      return r ? `require("${r}")` : m;
    });
    analysis.setModule(f, src, /\.(server|client)\.luau$/.test(f) ? "script" : "module");
  }
  let errors = 0;
  for (const { name, result } of analysis.checkModules(files)) {
    for (const d of result.diagnostics) {
      if (d.module !== name) continue;
      // The require rewrite above can leave ReplicatedStorage unused.
      if (d.code === "LocalUnused" && d.message.includes("'ReplicatedStorage'")) continue;
      // Enum types (Enum.KeyCode etc.) are lost with the Enum workaround above.
      if (/^Unknown type 'Enum\./.test(d.message)) continue;
      if (d.severity === "error") errors++;
      console.log(`${d.severity.toUpperCase()} ${d.module}:${d.location.begin.line + 1}:${d.location.begin.column + 1} [${d.kind} ${d.code}] ${d.message}`);
    }
  }
  console.log(`${files.length} files checked, ${errors} errors`);
  if (errors) process.exit(1);
}

const cmd = process.argv[2];
if (cmd === "test") await test();
else if (cmd === "check") await check();
else {
  console.log("usage: node luau.mjs test|check");
  process.exit(2);
}
