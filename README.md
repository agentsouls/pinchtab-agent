# pinchtab-agent

Browser control for AI agents. 13x cheaper than screenshots. No Docker.

**Works with:** Claude Code · Cursor · Windsurf · Aider · OpenClaw · Gemini CLI · OpenCode

---

## The problem

Screenshot-based browser tools cost 10,000+ tokens per page. Your agent burns context on pixels it doesn't need.

## The fix

PinchTab uses the **accessibility tree** — structured text, element refs, semantic roles. Same information, 12.5x less cost.

```
Extract page text:  10,000 tokens (screenshot) → 800 tokens (PinchTab)
50-page monitor:    $0.30 (screenshot)          → $0.01 (PinchTab)
```

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/agentsouls/pinchtab-agent/main/install.sh | bash
```

No Docker. No Playwright. Just Node.js 18+ and 12MB.

## MCP Config

```json
{
  "mcpServers": {
    "pinchtab-agent": {
      "command": "node",
      "args": ["~/.openclaw/skills/pinchtab-agent/mcp-server.js"]
    }
  }
}
```

## Tools

- `pt_navigate` — open URL
- `pt_snapshot` — accessibility tree (element refs)
- `pt_text` — clean text extraction
- `pt_click` — click by ref
- `pt_type` — type into input
- `pt_diff` — changed elements only (monitoring)
- `pt_screenshot` — screenshot when you need it
- `pt_close` / `pt_cleanup` — resource management

## Quick examples

```
# Scrape any JS-rendered page
pt_navigate(url="https://reddit.com/r/algotrading/new/")
pt_text()
→ clean post list, ~800 tokens

# Fill a form
pt_navigate(url="https://example.com/signup")
pt_snapshot(filter="interactive")
pt_type(ref="e3", text="my@email.com")
pt_click(ref="e5")

# Monitor for changes
pt_navigate(url="https://competitor.com/pricing")
pt_snapshot()  # baseline
# ... later ...
pt_diff()      # 50-200 tokens vs 10,000 full snapshot
```

## Pay once, use forever

**$12 USDC** — [agentsouls.xyz](https://agentsouls.xyz)

Support wallet: `GyPhG2mBWuWGBHou9cPfDdoPMnuPYcM9QhmY4VP26ggv`

## Credits

Built on [PinchTab](https://github.com/pinchtab/pinchtab) by Luigi Agosti and the PinchTab team.

MIT License
