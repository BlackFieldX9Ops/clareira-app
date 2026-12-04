// Cliente CDP mínimo (Chrome headless) com várias abas, toque emulado 390x844 e captura de erros de JS.
import { spawn } from "node:child_process";
import { rmSync } from "node:fs";
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
export async function abrirChrome({ extra = [] } = {}) {
  const port = 9400 + Math.floor(Math.random() * 400);
  rmSync(`/tmp/clareira-app-cdp-${port}`, { recursive: true, force: true }); // perfil limpo a cada execução
  const chrome = spawn("google-chrome", ["--headless=new", "--no-sandbox", "--disable-gpu", `--remote-debugging-port=${port}`, `--user-data-dir=/tmp/clareira-app-cdp-${port}`,
    "--hide-scrollbars", "--use-fake-ui-for-media-stream", "--use-fake-device-for-media-stream", "--autoplay-policy=no-user-gesture-required", ...extra, "about:blank"], { stdio: "ignore" });
  let info; for (let i = 0; i < 60; i++) { try { info = await (await fetch(`http://127.0.0.1:${port}/json/version`)).json(); break; } catch { await sleep(200); } }
  const ws = new WebSocket(info.webSocketDebuggerUrl); await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  let id = 0; const pend = new Map(), handlers = new Map();
  ws.onmessage = (m) => { const d = JSON.parse(m.data); if (d.id && pend.has(d.id)) { pend.get(d.id)(d); pend.delete(d.id); } else if (d.method && d.sessionId && handlers.has(d.sessionId)) handlers.get(d.sessionId)(d); };
  const send = (method, params = {}, sessionId) => new Promise((r, j) => { const i = ++id; const t = setTimeout(() => { pend.delete(i); j(new Error(`CDP sem resposta: ${method}`)); }, 25000); pend.set(i, (v) => { clearTimeout(t); r(v); }); ws.send(JSON.stringify({ id: i, method, params, sessionId })); });
  async function novaAba(nome, { separar = false, idioma = "pt-BR" } = {}) {
    const ctx = separar ? (await send("Target.createBrowserContext", { disposeOnDetach: true })).result.browserContextId : undefined;
    const { result: { targetId } } = await send("Target.createTarget", { url: "about:blank", ...(ctx ? { browserContextId: ctx } : {}) });
    const { result: { sessionId } } = await send("Target.attachToTarget", { targetId, flatten: true });
    const erros = [];
    handlers.set(sessionId, (d) => {
      if (d.method === "Runtime.exceptionThrown") erros.push(d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text);
      if (d.method === "Runtime.consoleAPICalled" && d.params.type === "error") erros.push(d.params.args.map((a) => a.value || a.description).join(" "));
    });
    const s = (m, p) => send(m, p, sessionId);
    await s("Runtime.enable"); await s("Page.enable"); await s("DOM.enable");
    await s("Emulation.setDeviceMetricsOverride", { width: 390, height: 844, deviceScaleFactor: 2, mobile: true });
    await s("Emulation.setTouchEmulationEnabled", { enabled: true, maxTouchPoints: 5 });
    await s("Emulation.setUserAgentOverride", { userAgent: "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36", acceptLanguage: idioma }); // celular em português (o app segue o idioma do aparelho na 1ª vez)
    const ev = async (expr) => { const r = await s("Runtime.evaluate", { expression: expr, awaitPromise: true, returnByValue: true }); if (r.result?.exceptionDetails) throw new Error(`[${nome}] ` + (r.result.exceptionDetails.exception?.description || r.result.exceptionDetails.text)); return r.result?.result?.value; };
    const frente = async () => { if (send.ativa !== sessionId) { await s("Page.bringToFront"); send.ativa = sessionId; await sleep(150); } };
    const aba = {
      nome, erros, s, ev,
      ir: async (url, ms = 900) => { await s("Page.navigate", { url }); await sleep(ms); await aba.esperar("document.readyState===\"complete\" && !document.getElementById(\"splash\")", 8000); },
      tocar: async (x, y) => { await frente(); await s("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [{ x, y }] }); await sleep(40); await s("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] }); await sleep(450); },
      async tocarEm(sel) {
        const pos = async () => ev(`(()=>{const e=document.querySelector(${JSON.stringify(sel)});if(!e)return null;e.scrollIntoView({block:"center"});const r=e.getBoundingClientRect();return [r.left+r.width/2,r.top+r.height/2]})()`);
        let achou = await pos(); for (let k = 0; !achou && k < 40; k++) { await sleep(200); achou = await pos(); } // espera a tela terminar de abrir (até 8 s)
        if (!achou) throw new Error(`[${nome}] não achei ${sel}`); await sleep(120); const p = await pos(); await aba.tocar(...p);
      },
      async digitar(sel, texto) { await aba.tocarEm(sel); await ev(`(()=>{const e=document.querySelector(${JSON.stringify(sel)});e.focus();e.value="";})()`); await s("Input.insertText", { text: texto }); await ev(`document.querySelector(${JSON.stringify(sel)}).dispatchEvent(new Event("input",{bubbles:true}))`); },
      async arquivo(sel, caminho) { const d = await s("DOM.getDocument", { depth: -1 }); const q = await s("DOM.querySelector", { nodeId: d.result.root.nodeId, selector: sel }); if (!q.result?.nodeId) throw new Error(`[${nome}] input ${sel} não existe`); await s("DOM.setFileInputFiles", { nodeId: q.result.nodeId, files: [caminho] }); await sleep(900); },
      async esperar(expr, ms = 6000) { const t = Date.now(); while (Date.now() - t < ms) { if (await ev(expr).catch(() => false)) return true; await sleep(150); } return false; },
      async print(caminho) { await frente(); const r = await s("Page.captureScreenshot", { format: "png" }); (await import("node:fs")).writeFileSync(caminho, Buffer.from(r.result.data, "base64")); },
      tema: (t) => s("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: t }] }),
    };
    return aba;
  }
  return { novaAba, fechar: () => { try { ws.close(); } catch { /* */ } chrome.kill(); } };
}
