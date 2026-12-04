// Edge Function "excluir-contas": apaga de vez as contas que passaram dos 30 dias de exclusão,
// começando pelos arquivos do Storage (o SQL não consegue apagar arquivos no Supabase) e depois o banco
// (public.excluir_contas_vencidas apaga posts, comentários, mensagens e conexões em cascata).
// Agende no painel: Integrations › Cron › nova tarefa › "Supabase Edge Function" › excluir-contas, todo dia 02:30 (UTC),
// com o cabeçalho x-webhook-secret = o mesmo WEBHOOK_SECRET das outras funções. Segredos: WEBHOOK_SECRET.
import { admin, json, webhookValido } from "../_shared/comum.ts";

export const BALDES = ["posts", "avatares", "mensagens"];

// lista tudo dentro da pasta <id>/ de um balde (inclui subpastas)
async function arquivosDe(sb: ReturnType<typeof admin>, balde: string, pasta: string): Promise<string[]> {
  const out: string[] = [];
  for (let pagina = 0; pagina < 50; pagina++) {
    const { data, error } = await sb.storage.from(balde).list(pasta, { limit: 1000, offset: pagina * 1000 });
    if (error || !data?.length) break;
    for (const f of data) {
      const caminho = `${pasta}/${f.name}`;
      if (f.id === null) out.push(...(await arquivosDe(sb, balde, caminho))); else out.push(caminho);
    }
    if (data.length < 1000) break;
  }
  return out;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ erro: "use POST" }, 405);
  if (!webhookValido(req)) return json({ erro: "não autorizado" }, 401);
  const sb = admin();
  const { data: vencidas, error } = await sb.from("perfis").select("id").not("exclusao_em", "is", null).lte("exclusao_em", new Date().toISOString());
  if (error) return json({ erro: error.message }, 500);
  let arquivos = 0;
  for (const { id } of vencidas ?? []) {
    for (const b of BALDES) {
      const lista = await arquivosDe(sb, b, id);
      for (let i = 0; i < lista.length; i += 500) { const { error: e } = await sb.storage.from(b).remove(lista.slice(i, i + 500)); if (!e) arquivos += lista.slice(i, i + 500).length; }
    }
  }
  const { data: contas, error: e2 } = await sb.rpc("excluir_contas_vencidas");
  if (e2) return json({ erro: e2.message, arquivos }, 500);
  return json({ contas, arquivos });
});
