// D3: the host bridge's pure functions and the MCP client's SSE parsing, in node (no browser, no network).
import assert from 'node:assert/strict';
import { classify, viewUri, visibleToApp, cleanCsp, buildCsp, injectCsp, allowAttribute, safeLink, fromView,
         cleanOrigin, cleanSandbox, judgeViewMessage } from '../../desktop/web/js/bridge-core.js';
import { parseSse, McpClient } from '../../desktop/web/js/mcp-client.js';

// JSON-RPC shape
assert.equal(classify({ jsonrpc: '2.0', id: 1, method: 'ping' }), 'request');
assert.equal(classify({ jsonrpc: '2.0', method: 'x' }), 'notification');
assert.equal(classify({ jsonrpc: '2.0', id: 1, result: {} }), 'response');
for (const bad of [null, 'x', [], {}, { jsonrpc: '1.0', id: 1, method: 'a' }, { jsonrpc: '2.0', id: {}, method: 'a' },
                   { jsonrpc: '2.0', id: 1, result: {}, error: {} }, { jsonrpc: '2.0', id: 1 }]) assert.equal(classify(bad), 'invalid', JSON.stringify(bad));

// tool linkage and visibility
assert.equal(viewUri({ _meta: { ui: { resourceUri: 'ui://a/b.html' } } }), 'ui://a/b.html');
assert.equal(viewUri({ _meta: { 'ui/resourceUri': 'ui://a/old.html' } }), 'ui://a/old.html');
assert.equal(viewUri({ _meta: { ui: { resourceUri: 'https://evil/' } } }), null);
assert.equal(visibleToApp({}), true);
assert.equal(visibleToApp({ _meta: { ui: { visibility: ['model'] } } }), false);
assert.equal(visibleToApp({ _meta: { ui: { visibility: ['app'] } } }), true);
assert.equal(visibleToApp({ _meta: { ui: { visibility: 'app' } } }), false);

// CSP: default, declared domains, and injection attempts
assert.equal(buildCsp(undefined), "default-src 'none'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self'; media-src 'self' data:; connect-src 'none'; frame-src 'none'; object-src 'none'; base-uri 'self'");
const c = buildCsp({ connectDomains: ['https://api.example.com', "https://x.com; script-src *", "'self'", 'https://a b'], resourceDomains: ['https://cdn.example.com'], frameDomains: ['https://f.example.com:8443'] });
assert.match(c, /connect-src https:\/\/api\.example\.com;/);
assert.match(c, /script-src 'self' 'unsafe-inline' https:\/\/cdn\.example\.com;/);
assert.match(c, /frame-src https:\/\/f\.example\.com:8443;/);
assert.ok(!c.includes('script-src *') && !c.includes("'self'; script"));
assert.equal(cleanCsp({ connectDomains: ['javascript:alert(1)', 'https://ok.dev'] }).dropped.length, 1);
// the CSP meta comes first, whatever the document holds
const doc = '<!doctype html><script>var s="<head>"</script><html><head></head></html>';
assert.ok(injectCsp(doc, "default-src 'none'").startsWith('<!doctype html><meta http-equiv="Content-Security-Policy" content="default-src \'none\'">'));
assert.ok(injectCsp('x', 'a"b').includes('a&quot;b'));

// permissions, links, origins, sandbox
assert.equal(allowAttribute({ camera: {}, clipboardWrite: {} }, []), '');
assert.equal(allowAttribute({ camera: {}, clipboardWrite: {}, microphone: {} }, ['clipboardWrite', 'camera']), 'camera; clipboard-write');
assert.equal(safeLink('https://example.com/a?b=1'), 'https://example.com/a?b=1');
for (const u of ['javascript:alert(1)', 'data:text/html,x', 'file:///etc/passwd', '/relative', '', 5, null]) assert.equal(safeLink(u), null, String(u));
assert.equal(cleanOrigin('http://localhost:8081', 'http://localhost:8080'), 'http://localhost:8081');
assert.equal(cleanOrigin('http://localhost:8080', 'http://localhost:8080'), null);   // not the host's own
assert.equal(cleanOrigin('http://localhost:8081/x', 'http://localhost:8080'), null);
assert.equal(cleanOrigin('', 'http://h'), null);
assert.equal(cleanSandbox('allow-same-origin allow-scripts allow-top-navigation'), 'allow-scripts');
assert.equal(cleanSandbox(undefined), 'allow-scripts allow-forms');

// event.source / origin check
const win = {}, other = {};
assert.equal(fromView({ source: win, origin: 'http://s:1' }, win, 'http://s:1'), true);
assert.equal(fromView({ source: other, origin: 'http://s:1' }, win, 'http://s:1'), false);
assert.equal(fromView({ source: win, origin: 'http://evil' }, win, 'http://s:1'), false);
assert.equal(fromView({ source: win, origin: 'null' }, win, undefined), false);
assert.equal(fromView({ source: win, origin: 'http://s:1' }, null, 'http://s:1'), false);

// what a view may ask
const tools = new Map([['shout', { name: 'shout', _meta: { ui: { visibility: ['app'] } } }], ['plain', { name: 'plain' }],
                       ['modelonly', { name: 'modelonly', _meta: { ui: { visibility: ['model'] } } }]]);
const st = (initialized = true) => ({ initialized, tools });
const req = (method, params, id = 1) => ({ jsonrpc: '2.0', id, method, params });
assert.equal(judgeViewMessage(req('ui/initialize', { protocolVersion: '2026-01-26' }), st(false)).kind, 'initialize');
assert.equal(judgeViewMessage(req('ui/initialize', {}), st(false)).code, -32602);
assert.equal(judgeViewMessage({ jsonrpc: '2.0', method: 'ui/notifications/initialized' }, st(false)).kind, 'initialized');
assert.equal(judgeViewMessage(req('tools/call', { name: 'shout' }), st(false)).code, -32002);   // before initialized
assert.equal(judgeViewMessage(req('ping'), st(false)).kind, 'respond');
assert.deepEqual(judgeViewMessage(req('tools/call', { name: 'shout', arguments: { text: 'a' } }), st()), { kind: 'tools-call', name: 'shout', args: { text: 'a' } });
assert.equal(judgeViewMessage(req('tools/call', { name: 'plain' }), st()).kind, 'tools-call');
assert.match(judgeViewMessage(req('tools/call', { name: 'modelonly' }), st()).message, /not available to views/);
assert.match(judgeViewMessage(req('tools/call', { name: 'nope' }), st()).message, /unknown tool/);
assert.equal(judgeViewMessage(req('tools/call', { name: 'shout', arguments: [] }), st()).code, -32602);
assert.equal(judgeViewMessage(req('tools/call', {}), st()).code, -32602);
assert.equal(judgeViewMessage(req('ui/open-link', { url: 'javascript:1' }), st()).code, -32000);
assert.deepEqual(judgeViewMessage(req('ui/open-link', { url: 'https://a.dev/' }), st()), { kind: 'open-link', url: 'https://a.dev/' });
assert.equal(judgeViewMessage(req('ui/message', {}), st()).code, -32601);
assert.equal(judgeViewMessage(req('ui/something-new', {}), st()).code, -32601);           // ui/ methods are never relayed
assert.equal(judgeViewMessage(req('prompts/get', { name: 'x' }), st()).code, -32601);     // nor anything else unlisted
assert.equal(judgeViewMessage(req('ui/request-display-mode', { mode: 'fullscreen' }), st()).result.mode, 'inline');
assert.deepEqual(judgeViewMessage({ jsonrpc: '2.0', method: 'ui/notifications/size-changed', params: { width: 10, height: 20 } }, st()), { kind: 'size', width: 10, height: 20 });
assert.equal(judgeViewMessage({ jsonrpc: '2.0', method: 'ui/notifications/size-changed', params: { width: 'x', height: 20 } }, st()).kind, 'drop');
assert.equal(judgeViewMessage({ jsonrpc: '2.0', method: 'ui/notifications/size-changed', params: { width: 1, height: 2 } }, st(false)).kind, 'drop');
assert.equal(judgeViewMessage('hi', st()).kind, 'drop');
assert.equal(judgeViewMessage({ jsonrpc: '2.0', id: 'h1', result: {} }, st()).kind, 'response');

// SSE parsing
assert.deepEqual(parseSse('event: message\r\ndata: {"a":1}\r\n\r\n: comment\ndata: x\ndata: y\n\n'), [{ event: 'message', data: '{"a":1}' }, { event: 'message', data: 'x\ny' }]);
assert.deepEqual(parseSse('data: last'), [{ event: 'message', data: 'last' }]);

// the client: session id, JSON and SSE replies, a 404 re-initialises once (a fake fetch)
const calls = [];
const reply = (body, { type = 'application/json', status = 200, sid } = {}) => ({ status, ok: status < 400,
  headers: { get: k => ({ 'content-type': type, 'mcp-session-id': sid }[k.toLowerCase()] ?? null) },
  text: async () => body, json: async () => JSON.parse(body) });
let sessions = 0;
const fake = async (url, init) => {
  const m = init.method === 'POST' ? JSON.parse(init.body) : { method: 'DELETE' };
  calls.push({ method: m.method, sid: init.headers['Mcp-Session-Id'], accept: init.headers.Accept, ver: init.headers['MCP-Protocol-Version'], ext: m.params?.capabilities?.extensions });
  if (m.method === 'initialize') return reply(`event: message\ndata: ${JSON.stringify({ jsonrpc: '2.0', id: m.id, result: { protocolVersion: '2025-06-18', capabilities: {}, serverInfo: { name: 's' } } })}\n\n`, { type: 'text/event-stream', sid: 'S' + ++sessions });
  if (m.method === 'notifications/initialized') return reply('', { status: 202 });
  if (m.method === 'tools/list' && calls.filter(c => c.method === 'tools/list').length === 1 && sessions === 1) return reply('gone', { status: 404 });
  if (m.method === 'tools/list') return reply(JSON.stringify({ jsonrpc: '2.0', id: m.id, result: { tools: [{ name: 't' }] } }));
  return reply('', { status: 202 });
};
const cl = new McpClient('/mcp/x/mcp', { fetch: fake });
assert.deepEqual(await cl.listTools(), [{ name: 't' }]);
assert.deepEqual(calls[0].ext, { 'io.modelcontextprotocol/ui': { mimeTypes: ['text/html;profile=mcp-app'] } });
assert.ok(calls[0].accept.includes('text/event-stream') && calls[0].sid === undefined);
assert.equal(calls.filter(c => c.method === 'initialize').length, 2);          // re-initialised after the 404
assert.equal(calls.at(-1).sid, 'S2'); assert.equal(calls.at(-1).ver, '2025-06-18');
console.log('desktop_bridge.test: ok');
