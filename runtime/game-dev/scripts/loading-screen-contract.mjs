// A Godot Web export boots only if the shell's inline script loads the engine
// script, constructs the engine and starts it, without throwing first. The
// exporter accepts any custom HTML shell, so check the exported (and the
// sharing-decorated) page before Preview or a release reports a game that can
// never leave its loading screen.
const ENGINE_SCRIPT = /(?:^|[^\w.$/-]|\.\/)index\.js\b/
const ENGINE_CREATE = /\bnew\s+(?:(?:window|globalThis|self)\s*\.\s*)?Engine\s*\(/
const ENGINE_START = /\.\s*startGame\s*\(/
const SCRIPT = /<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi
const JAVASCRIPT_TYPES = new Set(['', 'text/javascript', 'application/javascript', 'module'])
// document.getElementById('id') or document.querySelector('#id'), optionally followed by a
// direct member access (`?.` and other guarded forms are not member accesses).
const LOOKUP = /\bdocument\s*\.\s*(?:getElementById\s*\(\s*(["'`])([^"'`\\$]+)\1\s*\)|querySelector\s*\(\s*(["'`])#([\w-]+)\3\s*\))(\s*\.\s*([A-Za-z_$][\w$]*))?/g
// `const name = ` immediately before a lookup binds the node to a variable.
const BINDING = /\b(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*$/
// Only a lookup that ends the initializer binds the node itself; `lookup || fallback`,
// `lookup ?? fallback`, `lookup ? a : b` and `lookup?.member` bind something else.
const BOUND_LOOKUP_END = /^[ \t]*(?:[;,\r\n}]|$)/
// Strings and trailing `//` comments, matched in source order. Quoted strings stay on one
// line, so an apostrophe in a comment or a quote in a regex literal can only mispair locally.
const LEXEME = /'(?:\\[\s\S]|[^'\\\n])*'|"(?:\\[\s\S]|[^"\\\n])*"|`(?:\\[\s\S]|[^`\\])*`|\/\/[^\n]*/g
const SAFE_ID = /^[A-Za-z_][\w:.-]{0,63}$/
const SAFE_PROPERTY = /^[A-Za-z_$][\w$]{0,63}$/
const BOOT_FIX = "keep the runtime loading-shell.html boot sequence: load the engine script from '$GODOT_URL', create `new Engine({ ...config, canvas })` and `await engine.startGame({ onProgress })`"
const SHELL = "the project's custom HTML shell (export_presets.cfg custom_html_shell, usually web/loading.html)"
export const GAME_LOADING_SCREEN_RECOVERY = `Fix ${SHELL} and rebuild: ${BOOT_FIX}; ` +
  "treat decorative nodes as optional (`const node = document.getElementById('id'); if (node) ...`) or restore the element with that id. " +
  'Rebuilding without changing the shell will fail the same way.'

function describe(issue, shared) {
  if (issue.kind === 'engine_script') return "it never loads the Godot engine script (index.js, the exported '$GODOT_URL')"
  if (issue.kind === 'engine_create') return 'it never creates the engine with `new Engine(config)`'
  if (issue.kind === 'engine_start') return 'it never calls `engine.startGame(...)`'
  if (!issue.id) {
    return 'its boot script dereferences an element id the page does not contain' +
      (shared ? ' after Game sharing replaced its <title> and <link rel="icon"> tags' : '') +
      '; null-check every element lookup in the boot script or restore the element'
  }
  const access = issue.property ? `.${issue.property}` : ''
  return `its boot script reads document.getElementById('${issue.id}')${access} without a null check, but the page has no element with id="${issue.id}"` +
    (shared ? ' after Game sharing replaced its <title> and <link rel="icon"> tags' : '') +
    `; guard it (const node = document.getElementById('${issue.id}'); if (node) ...) or restore the element`
}

function boundedIssues(issues) {
  const result = []
  for (const issue of Array.isArray(issues) ? issues.slice(0, 8) : []) {
    if (['engine_script', 'engine_create', 'engine_start'].includes(issue?.kind)) result.push({ kind: issue.kind })
    else if (issue?.kind === 'missing_element') {
      // An id that cannot be echoed safely still reports the right problem, without the id.
      if (SAFE_ID.test(issue.id)) result.push({ kind: issue.kind, id: issue.id, ...(SAFE_PROPERTY.test(issue.property) ? { property: issue.property } : {}) })
      else if (!result.some(seen => seen.kind === 'missing_element' && !seen.id)) result.push({ kind: issue.kind })
    }
  }
  return result.length ? result : [{ kind: 'engine_start' }]
}

/** Only fixed templates and validated identifiers reach the message, so it may cross the release diagnostic boundary. */
export class GameLoadingScreenError extends Error {
  constructor(issues, { shared = false } = {}) {
    const bounded = boundedIssues(issues)
    super(`Game loading screen cannot start the game: ${bounded.map(issue => describe(issue, shared === true)).join('; ')}. ` +
      `Fix ${SHELL} and rebuild; ${BOOT_FIX}.`)
    this.name = 'GameLoadingScreenError'
    this.code = 'game_loading_screen_invalid'
    this.issues = bounded
    this.shared = shared === true
    this.recovery = GAME_LOADING_SCREEN_RECOVERY
  }
}

function inlineScripts(html) {
  const scripts = []
  for (const [, attributes, body] of html.matchAll(SCRIPT)) {
    if (/(?:^|\s)src\s*=/i.test(attributes)) continue
    const type = /(?:^|\s)type\s*=\s*(["']?)([^"'\s>]*)\1/i.exec(attributes)?.[2]?.toLowerCase() ?? ''
    if (JAVASCRIPT_TYPES.has(type)) scripts.push(body.replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/.*$/gm, ''))
  }
  return scripts
}

// Ids assigned anywhere in the page, including markup built by script and
// `.id =` / setAttribute('id', ...) assignments, count as present.
function declaredIds(html) {
  const ids = new Set()
  for (const match of html.matchAll(/(?<![\w-])id\s*=\s*(?:(["'`])([^"'`]*)\1|([^\s"'`>]+))/gi)) ids.add(match[2] ?? match[3])
  for (const match of html.matchAll(/setAttribute\s*\(\s*["'`]id["'`]\s*,\s*(["'`])([^"'`]*)\1/g)) ids.add(match[2])
  return ids
}

function escapeRegExp(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
}

// A node bound to `name` is dereferenced unguarded when the script reads `name.member`
// and never null-checks `name` (`if (name)`, `name &&`, `name?.`, `!name`, `name == null`, ...).
// `code` is the script with string literals blanked, so prose never reads as a member access.
function unguardedMember(code, name) {
  const variable = escapeRegExp(name)
  const guard = new RegExp(`(?<![\\w$.])${variable}\\s*(?:\\?|&&|\\|\\||[!=]==?)|!\\s*${variable}(?![\\w$])|\\b(?:if|while)\\s*\\(\\s*${variable}\\s*\\)`)
  if (guard.test(code)) return undefined
  return new RegExp(`(?<![\\w$.])${variable}\\s*\\.\\s*([A-Za-z_$][\\w$]*)`).exec(code)?.[1]
}

/** Returns the startup contract violations of an exported Godot index.html. */
export function godotLoadingScreenIssues(html) {
  const page = String(html).replace(/<!--[\s\S]*?-->/g, '')
  const scripts = inlineScripts(page)
  const boot = scripts.filter(script => ENGINE_CREATE.test(script) || ENGINE_START.test(script))
  const issues = []
  if (!ENGINE_SCRIPT.test(page)) issues.push({ kind: 'engine_script' })
  if (!boot.some(script => ENGINE_CREATE.test(script))) issues.push({ kind: 'engine_create' })
  if (!boot.some(script => ENGINE_START.test(script))) issues.push({ kind: 'engine_start' })
  // Only a throw inside the boot script stops the engine. An id is reported
  // when every lookup of it dereferences the result directly, either in place
  // or through an unguarded variable binding (`const bar = ...; bar.firstChild`),
  // so a lookup that is null-checked anywhere (`if (document.getElementById(id))`) passes.
  const lookups = new Map()
  for (const script of boot) {
    const code = script.replace(LEXEME, token => token.startsWith('//') ? '' : '""')
    for (const match of script.matchAll(LOOKUP)) {
      const id = match[2] ?? match[4]
      const bindsNode = !match[5] && BOUND_LOOKUP_END.test(script.slice(match.index + match[0].length))
      const binding = bindsNode ? BINDING.exec(script.slice(Math.max(0, match.index - 200), match.index))?.[1] : undefined
      const property = match[6] ?? (binding ? unguardedMember(code, binding) : undefined)
      const seen = lookups.get(id) ?? { direct: true, property }
      seen.direct &&= Boolean(property)
      lookups.set(id, seen)
    }
  }
  const ids = declaredIds(page)
  for (const [id, lookup] of lookups) {
    if (lookup.direct && !ids.has(id)) issues.push({ kind: 'missing_element', id, property: lookup.property })
  }
  return issues
}

/** Throws an actionable GameLoadingScreenError when the page cannot boot Godot. */
export function assertGodotLoadingScreen(html, { shared = false } = {}) {
  const issues = godotLoadingScreenIssues(html)
  if (issues.length) throw new GameLoadingScreenError(issues, { shared })
}
