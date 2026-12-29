// Headless tooling for the Luau sources.
//   node luau.mjs test [filter] - runs tests/*.spec.luau (optionally only paths containing filter)
//   node luau.mjs check  - strict type check of src/ with Roblox API definitions, and
//                          whether every file compiles (no more than 200 locals and such)
//   node luau.mjs guides [level06 ...] - ride levels again for the rider that shows stuck
//                          players the way (src/shared/GuideRides.luau). Run it after changing
//                          a level; without ids it does the ones whose ride no longer works.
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

// The wasm runtime caps module resolutions per run (32), which the level set outgrows,
// so each spec is bundled into one chunk: every module becomes a function in a table and
// require("./X") becomes a cached lookup. Error line numbers are mapped back to files.
const REQUIRE_RE = /require\("([^"]+)"\)/g;

function bundle(entry) {
  const order = [];
  const seen = new Set();
  const visit = (file) => {
    if (seen.has(file)) return;
    seen.add(file);
    const src = readFileSync(join(root, file), "utf8");
    for (const m of src.matchAll(REQUIRE_RE)) {
      const r = resolveSpec(m[1], file);
      if (!r) throw new Error(`${file}: cannot resolve require("${m[1]}")`);
      visit(r);
    }
    if (file !== entry) order.push(file);
  };
  visit(entry);
  const rewrite = (file) =>
    readFileSync(join(root, file), "utf8")
      .replace(REQUIRE_RE, (_, spec) => `__require(${JSON.stringify(resolveSpec(spec, file))})`)
      .replace(/^export type /gm, "type ");
  const lines = [
    "local __modules = {}",
    "local __loaded = {}",
    "local function __require(name)",
    "\tlocal m = __loaded[name]",
    "\tif m == nil then m = __modules[name](); __loaded[name] = m end",
    "\treturn m",
    "end",
  ];
  const map = []; // [bundleStartLine, file]
  for (const file of order) {
    lines.push(`__modules[${JSON.stringify(file)}] = function()`);
    map.push([lines.length + 1, file]);
    lines.push(...rewrite(file).split("\n"));
    lines.push("end");
  }
  map.push([lines.length + 1, entry]);
  lines.push(...rewrite(entry).split("\n"));
  const locate = (n) => {
    let hit = map[0];
    for (const e of map) if (e[0] <= n) hit = e;
    return `${hit[1]}:${n - hit[0] + 1}`;
  };
  return { source: lines.join("\n"), locate };
}

async function test() {
  const { Lua } = await import("@luau-rs/luau");
  const only = process.argv[3];
  const specs = walk(join(root, "tests"), (p) => p.endsWith(".spec.luau")).filter(
    (p) => !only || rel(p).includes(only),
  );
  let failed = 0;
  for (const spec of specs) {
    const name = rel(spec);
    const { source, locate } = bundle(name);
    const lua = await Lua.create({});
    lua.addEventListener?.("print", (e) => console.log(e.text));
    try {
      await lua.executeAsync(source, { name: "bundle" });
      console.log(`PASS ${name}`);
    } catch (err) {
      failed++;
      const msg = String(err?.message ?? err).replace(/bundle:(\d+)/g, (_, n) => locate(Number(n)));
      console.log(`FAIL ${name}\n${msg}`);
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
  // Limits of the compiler, which the analysis doesn't know. The files don't really run.
  const { Lua } = await import("@luau-rs/luau");
  const lua = await Lua.create({});
  for (const f of files) {
    const src = readFileSync(join(root, f), "utf8").replace(/^export type /gm, "type ");
    try {
      await lua.executeAsync(`if not ... then return end ${src}`, { name: "file" });
    } catch (err) {
      errors++;
      console.log(`ERROR ${f}: ${String(err?.message ?? err).split("\n")[0]}`);
    }
  }
  console.log(`${files.length} files checked, ${errors} errors`);
  if (errors) process.exit(1);
}

async function guides() {
  const { Lua } = await import("@luau-rs/luau");
  const file = join(root, "src/shared/GuideRides.luau");
  const rides = new Map(
    [...readFileSync(file, "utf8").matchAll(/^\t(\w+) = "([^"]*)",$/gm)].map((m) => [m[1], m[2]]),
  );
  const run = async (entry, ids, onLine) => {
    const { source, locate } = bundle(entry);
    const lua = await Lua.create({});
    lua.addEventListener?.("print", (e) => onLine(e.text.trim()));
    const list = ids.map((id) => JSON.stringify(id)).join(", ");
    try {
      await lua.executeAsync(`local LEVELS = { ${list} } ${source}`, { name: "bundle" });
    } catch (err) {
      throw new Error(String(err?.message ?? err).replace(/bundle:(\d+)/g, (_, n) => locate(Number(n))));
    }
  };
  let ids = process.argv.slice(3);
  if (ids.length === 0) await run("tests/helpers/GuideCheck.luau", [], (id) => ids.push(id));
  let failed = 0;
  for (const id of ids) {
    await run("tests/helpers/GuideMaker.luau", [id], (line) => {
      const [, name, status, ride] = line.match(/^(\w+) (\w+) (.*)$/);
      console.log(`${name}: ${status}`);
      if (status === "finished") rides.set(name, ride);
      else failed++;
    });
  }
  const lines = [...rides].sort(([a], [b]) => (a < b ? -1 : 1)).map(([id, ride]) => `\t${id} = "${ride}",`);
  writeFileSync(
    file,
    `--!strict
-- A good ride through each level, for the rider that shows stuck players the way
-- (shared/Guide says how to read them). Written by \`node tools/luau.mjs guides\`; run that
-- after changing a level.

return {
${lines.join("\n")}
} :: { [string]: string }
`,
  );
  if (failed) process.exit(1);
}

const cmd = process.argv[2];
if (cmd === "test") await test();
else if (cmd === "check") await check();
else if (cmd === "guides") await guides();
else {
  console.log("usage: node luau.mjs test|check|guides");
  process.exit(2);
}
