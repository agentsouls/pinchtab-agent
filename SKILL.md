---
name: pinchtab-agent
description: "Browser control for AI agents via PinchTab — accessibility tree snapshots, click, type, scrape, and monitor pages without screenshots. 13x cheaper than screenshot-based tools. No Docker, no Playwright overhead. Use when: scraping JS-rendered sites, filling web forms, monitoring pages for changes, extracting structured text, running multi-tab parallel tasks. Works with Claude Code, Cursor, Windsurf, Aider, OpenClaw, Gemini CLI, Codex."
metadata:
  { "openclaw": { "emoji": "📌", "requires": { "anyBins": ["node"] } } }
---

# pinchtab-agent

Browser control for AI agents at a fraction of the cost. PinchTab uses an **accessibility tree** instead of screenshots — your agent sees structured element refs, not pixel grids.

## Why PinchTab

| Task | Screenshot tool | PinchTab | Savings |
|------|----------------|----------|---------|
| Extract article text | ~10,000 tokens | ~800 tokens | **12.5x** |
| Find interactive elements | ~10,500 tokens | ~3,600 tokens | **3x** |
| Monitor 50 pages | ~$0.30 | ~$0.01 | **30x** |

**No Docker. No Playwright. No Puppeteer.** Just a 12MB binary + this MCP server.

## Installation

```bash
curl -fsSL https://raw.githubusercontent.com/agentsouls/pinchtab-agent/main/install.sh | bash
```

**What it does:**
1. Installs the PinchTab binary via npm (~12MB, no extra deps)
2. Starts PinchTab as a background service (port 9867, auto-starts at login on macOS)
3. Installs the MCP server at `~/.openclaw/skills/pinchtab-agent/`

**Requirements:** Node.js 18+, macOS/Linux.

## Wiring MCP (Claude Code / Cursor / Windsurf)

Add to your MCP config (`claude_desktop_config.json` or `.cursor/mcp.json`):

```json
{
  "mcpServers": {
    "pinchtab-agent": {
      "command": "node",
      "args": ["/Users/you/.openclaw/skills/pinchtab-agent/mcp-server.js"]
    }
  }
}
```

**OpenClaw:** Skill is auto-loaded from `SKILL.md` — no config needed.

## Tools

| Tool | What it does | Token cost |
|------|-------------|------------|
| `pt_navigate` | Open URL in browser tab, returns tabId | ~0 |
| `pt_snapshot` | Get accessibility tree (element refs for click/type) | ~800-3,600 |
| `pt_text` | Extract clean readable text from page | ~800 |
| `pt_click` | Click element by ref (e.g. `e5`) | ~0 |
| `pt_type` | Type text into input by ref | ~0 |
| `pt_screenshot` | Capture screenshot (use sparingly) | ~4,000+ |
| `pt_diff` | Get only changed elements since last snapshot | ~50-200 |
| `pt_close` | Close tab and free memory | ~0 |
| `pt_cleanup` | Shut down browser instance | ~0 |

## Usage Examples

### 1. Extract clean text from any page

```
pt_navigate({ url: "https://techcrunch.com/2026/03/11/ai-news" })
pt_text()
→ Returns: clean article text, ~800 tokens
```

### 2. Fill a web form

```
pt_navigate({ url: "https://example.com/contact" })
pt_snapshot({ filter: "interactive" })
→ Returns refs: e3 (name input), e4 (email), e5 (submit button)

pt_type({ ref: "e3", text: "John Smith" })
pt_type({ ref: "e4", text: "john@example.com" })
pt_click({ ref: "e5" })
```

### 3. Monitor a page for changes (price tracker, news)

```
pt_navigate({ url: "https://store.com/product/42" })
pt_snapshot()
→ Establish baseline

# ... 10 minutes later ...
pt_diff()
→ Returns only changed elements (50-200 tokens vs 10,000 full snapshot)
```

### 4. Scrape 20 pages in parallel (multi-tab)

```
# Open multiple tabs by calling pt_navigate for each URL
# Each returns a tabId — pass tabId to subsequent calls
pt_navigate({ url: "https://site1.com" })  → tabId: "tab_abc"
pt_navigate({ url: "https://site2.com" })  → tabId: "tab_def"
pt_navigate({ url: "https://site3.com" })  → tabId: "tab_ghi"

# Extract from each
pt_text({ tabId: "tab_abc" })
pt_text({ tabId: "tab_def" })
pt_text({ tabId: "tab_ghi" })
```

### 5. Scrape GitHub trending (JS-rendered)

```
pt_navigate({ url: "https://github.com/trending?since=daily" })
pt_text()
→ Returns full trending list, clean text, no HTML noise
```

### 6. Reddit thread scraping

```
pt_navigate({ url: "https://reddit.com/r/algotrading/new/" })
pt_text()
→ Returns post titles and snippets, ~800 tokens
```

## Stealth Mode

For sites with bot detection:

```
pt_navigate({ url: "https://protected-site.com", stealth: "light" })
```

Options: `none` (default), `light` (basic spoofing), `full` (max stealth).

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `PINCHTAB_PORT` | `9867` | PinchTab server port |

## vs. Other Tools

| Tool | Size | Docker | Token cost | Shadow DOM |
|------|------|--------|------------|------------|
| **pinchtab-agent** | 12MB | ❌ None | ~800/page | ❌ No |
| playwright-exec | ~300MB (Chromium) | ❌ None | Varies | ✅ Yes |
| BDuba/pinchtab-mcp | 12MB | ✅ Required | ~800/page | ❌ No |
| OpenClaw browser tool | Built-in | ❌ None | ~800/page | ❌ No |

**When to use playwright-exec instead:** Salesforce SLDS comboboxes, React shadow DOM portals, ARIA tree components that accessibility trees misread.

## Troubleshooting

**PinchTab not running:** `curl http://localhost:9867/` should return `{"status":"ok"}`. If not, run `pinchtab serve --port 9867 &`.

**`pt_navigate` fails:** Check the URL is accessible and PinchTab server is running.

**Element not found after snapshot:** Refs (e0, e1, ...) are stable within a page session but reset on navigation. Always re-snapshot after navigation.

**Rate limited / bot detected:** Use `stealth: "light"` or `stealth: "full"` in `pt_navigate`.
