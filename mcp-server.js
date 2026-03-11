#!/usr/bin/env node
'use strict';

/**
 * pinchtab-agent MCP Server
 * Exposes PinchTab browser control as MCP tools for Claude Code, Cursor, OpenClaw, etc.
 * Connects to a running PinchTab instance at localhost:9867
 */

const http = require('http');
const readline = require('readline');

const PINCHTAB_PORT = process.env.PINCHTAB_PORT || 9867;
const PINCHTAB_BASE = `http://localhost:${PINCHTAB_PORT}`;

// ─── State ────────────────────────────────────────────────────────────────────
let currentTabId = null;
let currentInstanceId = null;

// ─── PinchTab HTTP helpers ────────────────────────────────────────────────────

function ptRequest(method, path, body = null) {
  return new Promise((resolve, reject) => {
    const url = new URL(PINCHTAB_BASE + path);
    const opts = {
      hostname: url.hostname,
      port: url.port,
      path: url.pathname + url.search,
      method,
      headers: body ? { 'Content-Type': 'application/json' } : {},
    };
    const req = http.request(opts, res => {
      let raw = '';
      res.on('data', c => raw += c);
      res.on('end', () => {
        if (!raw.trim()) return resolve(null);
        try { resolve(JSON.parse(raw)); }
        catch { resolve(raw); }
      });
    });
    req.on('error', reject);
    if (body) req.write(JSON.stringify(body));
    req.end();
  });
}

async function ensureInstance() {
  if (currentInstanceId) return currentInstanceId;
  const inst = await ptRequest('POST', '/instances/launch', {
    name: 'mcp-agent',
    mode: 'headless',
  });
  currentInstanceId = inst.id;
  return currentInstanceId;
}

// ─── Tool implementations ─────────────────────────────────────────────────────

async function ptNavigate({ url, stealth = 'none' }) {
  await ensureInstance();
  const resp = await ptRequest('POST', `/instances/${currentInstanceId}/tabs/open`, {
    url,
    stealth,
  });
  if (!resp) throw new Error('Failed to open tab');
  currentTabId = resp.tabId || resp.id || Object.keys(resp).find(k => k.includes('tab'));
  // Wait for load
  await new Promise(r => setTimeout(r, 1500));
  return { tabId: currentTabId, url, status: 'loaded' };
}

async function ptSnapshot({ tabId, format = 'compact', filter = '' }) {
  const tid = tabId || currentTabId;
  if (!tid) throw new Error('No active tab. Call pt_navigate first.');
  let path = `/tabs/${tid}/snapshot`;
  if (filter) path += `?filter=${filter}`;
  const snap = await ptRequest('GET', path);
  if (!snap) throw new Error('No snapshot returned');
  return {
    tabId: tid,
    title: snap.title,
    url: snap.url,
    refs: (snap.refs || snap.nodes || []).length,
    html: snap.html || snap.accessibility || '',
  };
}

async function ptText({ tabId, url } = {}) {
  if (url) await ptNavigate({ url });
  const tid = tabId || currentTabId;
  if (!tid) throw new Error('No active tab. Call pt_navigate first.');
  const text = await ptRequest('GET', `/tabs/${tid}/text`);
  if (typeof text === 'string') return { tabId: tid, text };
  return { tabId: tid, text: text?.text || JSON.stringify(text) };
}

async function ptClick({ ref, tabId }) {
  const tid = tabId || currentTabId;
  if (!tid) throw new Error('No active tab.');
  const resp = await ptRequest('POST', `/tabs/${tid}/click`, { ref });
  await new Promise(r => setTimeout(r, 500));
  return { tabId: tid, ref, result: resp || 'clicked' };
}

async function ptType({ ref, text, tabId, submit = false }) {
  const tid = tabId || currentTabId;
  if (!tid) throw new Error('No active tab.');
  const resp = await ptRequest('POST', `/tabs/${tid}/type`, { ref, text });
  if (submit) await ptRequest('POST', `/tabs/${tid}/keyboard`, { key: 'Enter' });
  await new Promise(r => setTimeout(r, 300));
  return { tabId: tid, ref, typed: text, result: resp || 'typed' };
}

async function ptScreenshot({ tabId } = {}) {
  const tid = tabId || currentTabId;
  if (!tid) throw new Error('No active tab.');
  const resp = await ptRequest('GET', `/tabs/${tid}/screenshot`);
  if (!resp) throw new Error('No screenshot returned');
  const data = resp.data || resp.image || resp;
  return { tabId: tid, format: 'base64', data: typeof data === 'string' ? data.slice(0, 100) + '...' : '[binary]', message: 'Screenshot captured' };
}

async function ptDiff({ tabId } = {}) {
  const tid = tabId || currentTabId;
  if (!tid) throw new Error('No active tab.');
  const snap = await ptRequest('GET', `/tabs/${tid}/snapshot?diff=true`);
  return {
    tabId: tid,
    changed: snap?.changed || snap?.refs || [],
    summary: `${(snap?.changed || snap?.refs || []).length} elements changed`,
  };
}

async function ptClose({ tabId } = {}) {
  const tid = tabId || currentTabId;
  if (!tid) return { message: 'No active tab to close' };
  await ptRequest('DELETE', `/tabs/${tid}`);
  if (tid === currentTabId) currentTabId = null;
  return { closed: tid };
}

async function ptCleanup() {
  if (!currentInstanceId) return { message: 'No active instance' };
  await ptRequest('DELETE', `/instances/${currentInstanceId}`);
  currentInstanceId = null;
  currentTabId = null;
  return { message: 'Instance cleaned up' };
}

// ─── Tool registry ────────────────────────────────────────────────────────────

const TOOLS = [
  {
    name: 'pt_navigate',
    description: 'Open a URL in a browser tab. Returns tabId for use in subsequent calls. PinchTab uses an accessibility tree — 13x cheaper than screenshot-based tools.',
    inputSchema: {
      type: 'object',
      properties: {
        url: { type: 'string', description: 'URL to navigate to' },
        stealth: { type: 'string', enum: ['none', 'light', 'full'], description: 'Bot detection avoidance. Use "light" for sites with basic bot detection.' },
      },
      required: ['url'],
    },
  },
  {
    name: 'pt_snapshot',
    description: 'Get the accessibility tree snapshot of the current page. Returns element refs (e0, e1, ...) for use with pt_click and pt_type. Much cheaper than screenshots.',
    inputSchema: {
      type: 'object',
      properties: {
        tabId: { type: 'string', description: 'Tab ID (uses current tab if omitted)' },
        filter: { type: 'string', enum: ['', 'interactive'], description: 'Filter to interactive elements only (buttons, inputs, links)' },
      },
    },
  },
  {
    name: 'pt_text',
    description: 'Extract clean text from the current page. No HTML overhead — ~800 tokens average. Optionally navigate to a URL first.',
    inputSchema: {
      type: 'object',
      properties: {
        tabId: { type: 'string', description: 'Tab ID (uses current tab if omitted)' },
        url: { type: 'string', description: 'Optional: navigate to this URL first, then extract text' },
      },
    },
  },
  {
    name: 'pt_click',
    description: 'Click an element by its ref from pt_snapshot (e.g. "e5"). Uses real browser events — works on JS-heavy sites.',
    inputSchema: {
      type: 'object',
      properties: {
        ref: { type: 'string', description: 'Element ref from snapshot (e.g. "e5", "e23")' },
        tabId: { type: 'string', description: 'Tab ID (uses current tab if omitted)' },
      },
      required: ['ref'],
    },
  },
  {
    name: 'pt_type',
    description: 'Type text into an input element identified by its ref from pt_snapshot.',
    inputSchema: {
      type: 'object',
      properties: {
        ref: { type: 'string', description: 'Element ref from snapshot (e.g. "e12")' },
        text: { type: 'string', description: 'Text to type' },
        tabId: { type: 'string', description: 'Tab ID (uses current tab if omitted)' },
        submit: { type: 'boolean', description: 'Press Enter after typing (default: false)' },
      },
      required: ['ref', 'text'],
    },
  },
  {
    name: 'pt_screenshot',
    description: 'Capture a screenshot of the current page (base64). Use sparingly — accessibility tree (pt_snapshot) is 13x cheaper for most tasks.',
    inputSchema: {
      type: 'object',
      properties: {
        tabId: { type: 'string', description: 'Tab ID (uses current tab if omitted)' },
      },
    },
  },
  {
    name: 'pt_diff',
    description: 'Get only the elements that changed since the last snapshot. Use for monitoring/change detection — returns 50-200 tokens vs 10,000 for a full snapshot.',
    inputSchema: {
      type: 'object',
      properties: {
        tabId: { type: 'string', description: 'Tab ID (uses current tab if omitted)' },
      },
    },
  },
  {
    name: 'pt_close',
    description: 'Close the current tab and free memory.',
    inputSchema: {
      type: 'object',
      properties: {
        tabId: { type: 'string', description: 'Tab ID (closes current tab if omitted)' },
      },
    },
  },
  {
    name: 'pt_cleanup',
    description: 'Shut down the browser instance and free all resources. Call when done with all browser tasks.',
    inputSchema: { type: 'object', properties: {} },
  },
];

const TOOL_HANDLERS = {
  pt_navigate: ptNavigate,
  pt_snapshot: ptSnapshot,
  pt_text: ptText,
  pt_click: ptClick,
  pt_type: ptType,
  pt_screenshot: ptScreenshot,
  pt_diff: ptDiff,
  pt_close: ptClose,
  pt_cleanup: ptCleanup,
};

// ─── MCP stdio protocol ───────────────────────────────────────────────────────

function send(obj) {
  process.stdout.write(JSON.stringify(obj) + '\n');
}

function err(id, code, message) {
  send({ jsonrpc: '2.0', id, error: { code, message } });
}

async function handleRequest(req) {
  const { id, method, params } = req;

  if (method === 'initialize') {
    return send({
      jsonrpc: '2.0', id,
      result: {
        protocolVersion: '2024-11-05',
        serverInfo: { name: 'pinchtab-agent', version: '1.0.0' },
        capabilities: { tools: {} },
      },
    });
  }

  if (method === 'tools/list') {
    return send({ jsonrpc: '2.0', id, result: { tools: TOOLS } });
  }

  if (method === 'tools/call') {
    const { name, arguments: args = {} } = params;
    const handler = TOOL_HANDLERS[name];
    if (!handler) return err(id, -32601, `Unknown tool: ${name}`);
    try {
      const result = await handler(args);
      return send({
        jsonrpc: '2.0', id,
        result: {
          content: [{ type: 'text', text: JSON.stringify(result, null, 2) }],
          isError: false,
        },
      });
    } catch (e) {
      return send({
        jsonrpc: '2.0', id,
        result: {
          content: [{ type: 'text', text: `Error: ${e.message}` }],
          isError: true,
        },
      });
    }
  }

  if (method === 'notifications/initialized') return; // ack, no response
  if (method === 'ping') return send({ jsonrpc: '2.0', id, result: {} });

  return err(id, -32601, `Method not found: ${method}`);
}

// ─── Entry point ──────────────────────────────────────────────────────────────

const rl = readline.createInterface({ input: process.stdin, terminal: false });

rl.on('line', async line => {
  const trimmed = line.trim();
  if (!trimmed) return;
  try {
    const req = JSON.parse(trimmed);
    await handleRequest(req);
  } catch (e) {
    process.stderr.write(`[pinchtab-agent] Parse error: ${e.message}\n`);
  }
});

process.stderr.write(`[pinchtab-agent] MCP server ready — PinchTab at ${PINCHTAB_BASE}\n`);
