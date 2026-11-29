// Montagem do e-mail e lista de destinatários do alerta de moderação.
import { admin, corta } from "../_shared/comum.ts";

const MOTIVOS: Record<string, string> = { spam: "Spam", assedio: "Assédio ou bullying", odio: "Discurso de ódio", nudez: "Nudez ou conteúdo sexual", violencia: "Violência", falso: "Informação falsa / golpe", outro: "Outro motivo" };
const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!));

export async function destinatarios(sb: ReturnType<typeof admin>) {
  const fixos = (Deno.env.get("MODERACAO_EMAILS") ?? "").split(",").map((s) => s.trim()).filter(Boolean);
  if (fixos.length) return fixos;
  const { data: mods } = await sb.from("perfis").select("id").eq("moderador", true).limit(20);
  const emails = await Promise.all((mods ?? []).map(async (m) => (await sb.auth.admin.getUserById(m.id)).data.user?.email));
  return emails.filter(Boolean) as string[];
}

export function montarEmail(tabela: string, r: Record<string, any>, quem: string, app: string) {
  if (tabela === "denuncias") {
    const assunto = `Nova denúncia: ${MOTIVOS[r.motivo] ?? r.motivo} (${r.alvo_tipo})`;
    const html = `<p><b>${esc(quem)}</b> denunciou um(a) <b>${esc(r.alvo_tipo)}</b>.</p>
      <p>Motivo: <b>${esc(MOTIVOS[r.motivo] ?? r.motivo)}</b>${r.detalhe ? `<br>Detalhe: ${esc(corta(r.detalhe, 300))}` : ""}</p>
      ${r.trecho ? `<blockquote style="border-left:3px solid #1E6BFF;margin:0;padding:4px 10px;color:#444">${esc(corta(r.trecho, 400))}</blockquote>` : ""}
      <p><a href="${app}#/moderacao" style="background:#1E6BFF;color:#fff;padding:10px 16px;border-radius:10px;text-decoration:none">Abrir a fila de moderação</a></p>`;
    return { assunto, html };
  }
  const assunto = `Pedido de revisão de suspensão: ${quem}`;
  const html = `<p><b>${esc(quem)}</b> pediu para revisar a suspensão da conta:</p>
    <blockquote style="border-left:3px solid #1E6BFF;margin:0;padding:4px 10px;color:#444">${esc(corta(r.texto ?? "", 1000))}</blockquote>
    <p><a href="${app}#/revisoes" style="background:#1E6BFF;color:#fff;padding:10px 16px;border-radius:10px;text-decoration:none">Abrir pedidos de revisão</a></p>`;
  return { assunto, html };
}

