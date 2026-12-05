// Texto de cada notificação (igual ao que aparece na tela Notificações do app).
import { corta } from "../_shared/comum.ts";

export type Aviso = { titulo: string; corpo: string; link: string; tag: string };

// grupo de preferência (Ajustes › Notificações) de cada tipo; null = sempre manda
export const GRUPO: Record<string, string | null> = {
  curtida: "curtidas", comentario: "comentarios", repost: "compartilhamentos", seguiu: "seguidores", pedido: "seguidores", aceitou: "seguidores",
  conexao_pedido: "conexoes", conexao_aceita: "conexoes", grupo: "grupos", mencao: "mencoes", resposta: "respostas",
  curtida_comentario: "curtidas_comentarios", reacao_clarao: "reacoes_claroes",
  marcou: "marcacoes", encontro: "encontros", encontro_comentario: "encontros", lembrete: "encontros",
};

export function textoNotificacao(n: Record<string, any>, ator: string, extra: { encontro?: string; grupo?: string; emoji?: string } = {}): Aviso {
  const e = extra.encontro ? `“${corta(extra.encontro, 60)}”` : "seu encontro";
  const frases: Record<string, string> = {
    curtida: `${ator} curtiu seu post`, comentario: `${ator} comentou no seu post`, seguiu: `${ator} começou a seguir você`,
    grupo: `${ator} entrou no grupo ${extra.grupo ?? ""}`.trim(), pedido: `${ator} quer seguir você`, aceitou: `${ator} aceitou seu pedido para seguir`,
    encontro: `${ator} confirmou presença em ${e}`, encontro_comentario: `${ator} escreveu na conversa de ${e}`,
    lembrete: `Amanhã tem ${e}. Não esquece!`, marcou: `${ator} marcou você num post`, repost: `${ator} repostou seu post`,
    conexao_pedido: `${ator} quer se conectar com você`, conexao_aceita: `${ator} aceitou sua conexão`, mencao: `${ator} mencionou você`,
    resposta: `${ator} respondeu ao seu comentário`, curtida_comentario: `${ator} curtiu seu comentário`, reacao_clarao: `${ator} reagiu ao seu Momento${extra.emoji ? ` ${extra.emoji}` : ""}`,
  };
  const link = n.encontro_id ? `#/encontro/${n.encontro_id}` : n.post_id ? `#/post/${n.post_id}`
    : n.tipo === "pedido" ? "#/pedidos" : n.tipo === "conexao_pedido" ? "#/conexoes" : n.tipo === "reacao_clarao" ? "#/notificacoes" : n.grupo_id ? `#/grupo/${n.grupo_id}` : "#/notificacoes";
  return { titulo: "Clareira", corpo: frases[n.tipo] ?? "Você tem uma novidade na Clareira", link, tag: `n-${n.tipo}-${n.post_id ?? n.encontro_id ?? n.ator}` };
}

export function textoMensagem(m: Record<string, any>, ator: string, grupo: string | null): Aviso {
  const conteudo = m.midia_tipo === "audio" ? "🎤 Mensagem de voz" : m.midia_tipo === "foto" ? "📷 Foto" : m.midia_tipo === "video" ? "🎬 Vídeo" : corta(m.texto ?? "", 140);
  return { titulo: grupo ? `${ator} · ${grupo}` : ator, corpo: conteudo, link: `#/chat/${m.conversa_id}`, tag: `c-${m.conversa_id}` };
}
