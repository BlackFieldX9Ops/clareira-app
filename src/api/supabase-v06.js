// v0.6 no Supabase: conexões, melhores amigos, conta (senha, termos, exclusão em 30 dias), fixar/editar posts, reações aos Momentos.
// As regras valem no banco (RLS e funções da migração 8); aqui só chamamos.
export function metodosV06Supabase({ sb, ok, uid, perfisPorId, pub, subir, api, definirEu, perfisCache }) {
  const par = (id) => `and(de.eq.${uid()},para.eq.${id}),and(de.eq.${id},para.eq.${uid()})`;
  const meuEmail = async () => (await sb.auth.getUser()).data.user?.email || "";
  const m = {
    // ---------- conta ----------
    async infoConta() {
      const [{ data: u }, priv, p] = await Promise.all([sb.auth.getUser(), api.meusDados(), sb.from("perfis").select("usuario, criado_em").eq("id", uid()).maybeSingle()]);
      return { usuario: p.data?.usuario || "", email: u.user?.email || "", nascimento: priv.nascimento || null, criado_em: p.data?.criado_em || u.user?.created_at, termos_em: priv.termos_em || null };
    },
    // confere a senha atual entrando de novo com ela (não troca de conta: é o mesmo e-mail)
    async conferirSenha(senha) {
      const { error } = await sb.auth.signInWithPassword({ email: await meuEmail(), password: senha || "" });
      if (error) throw new Error(/rate limit/i.test(error.message) ? "Muitas tentativas. Espere um pouco e tente de novo." : "Senha atual incorreta.");
    },
    async trocarSenhaSegura(atual, nova) {
      if ((nova || "").length < 8) throw new Error("A nova senha precisa ter pelo menos 8 caracteres.");
      await m.conferirSenha(atual); ok(await sb.auth.updateUser({ password: nova }));
    },
    // tela "Confirme seus dados": nascimento (18+) e aceite dos Termos com a hora do servidor
    async confirmarDados({ nascimento }) {
      if (nascimento) ok(await sb.from("perfis_privados").upsert({ id: uid(), nascimento, atualizado_em: new Date().toISOString() }));
      ok(await sb.rpc("aceitar_termos"));
    },
    async atualizarCampos(mud) { definirEu(ok(await sb.from("perfis").update(mud).eq("id", uid()).select().single())); return api.eu(); },
    async trocarCapa(blob) { return m.atualizarCampos({ capa_url: blob ? pub("avatares", await subir("avatares", uid(), blob)) : null }); },
    async agendarExclusao(senha) { await m.conferirSenha(senha); const t = ok(await sb.rpc("agendar_exclusao")); await m.recarregarEu(); return t; },
    async cancelarExclusao() { ok(await sb.rpc("cancelar_exclusao")); await m.recarregarEu(); },
    async recarregarEu() { const p = ok(await sb.from("perfis").select("*").eq("id", uid()).maybeSingle()); if (p) definirEu(p); return api.eu(); },

    // ---------- conexões (dos dois lados: só conta quando a outra pessoa aceita) ----------
    async conexaoCom(id) {
      if (!id || id === uid()) return null;
      const r = ok(await sb.from("conexoes").select("de, para, aceita").or(par(id)))[0];
      return !r ? null : r.aceita ? "conectados" : r.de === uid() ? "enviado" : "recebido";
    },
    async pedirConexao(id) { return ok(await sb.rpc("pedir_conexao", { p_outro: id })); },
    async responderConexao(id, aceitar) { ok(await sb.rpc("responder_conexao", { p_outro: id, p_aceitar: !!aceitar })); },
    async desfazerConexao(id) { ok(await sb.from("conexoes").delete().or(par(id))); },
    async pedidosConexao() {
      const rs = ok(await sb.from("conexoes").select("de, criado_em").eq("para", uid()).eq("aceita", false).order("criado_em", { ascending: false }));
      const get = await perfisPorId(rs.map((r) => r.de)); return rs.map((r) => ({ ...get(r.de), pedido_em: r.criado_em }));
    },
    async pedidosConexaoEnviados() {
      const rs = ok(await sb.from("conexoes").select("para, criado_em").eq("de", uid()).eq("aceita", false).order("criado_em", { ascending: false }));
      const get = await perfisPorId(rs.map((r) => r.para)); return rs.map((r) => ({ ...get(r.para), pedido_em: r.criado_em }));
    },
    async minhasConexoes() {
      const rs = ok(await sb.from("conexoes").select("de, para, aceita_em").eq("aceita", true).order("aceita_em", { ascending: false }).limit(500));
      const ids = rs.map((r) => (r.de === uid() ? r.para : r.de)); const get = await perfisPorId(ids); return ids.map(get);
    },

    // ---------- melhores amigos (lista privada; ninguém é avisado) ----------
    async melhoresAmigos() {
      const ids = ok(await sb.from("melhores_amigos").select("amigo").eq("dono", uid()).order("criado_em", { ascending: false })).map((r) => r.amigo);
      const get = await perfisPorId(ids); return ids.map(get);
    },
    async definirMelhorAmigo(id, on) {
      if (on) { const { error } = await sb.from("melhores_amigos").insert({ dono: uid(), amigo: id }); if (error && error.code !== "23505") throw new Error(error.message.includes("security") ? "Não dá para adicionar essa pessoa." : error.message); }
      else ok(await sb.from("melhores_amigos").delete().eq("dono", uid()).eq("amigo", id));
    },
    async candidatosMelhores() {
      const [a, b] = await Promise.all([api.conexoes(uid(), "seguindo"), api.conexoes(uid(), "seguidores")]);
      const vistos = new Set(); return [...a, ...b].filter((p) => p?.id && !vistos.has(p.id) && vistos.add(p.id));
    },

    // ---------- posts ----------
    async editarLegenda(id, legenda) { if (!ok(await sb.from("posts").update({ legenda: (legenda || "").slice(0, 2200) }).eq("id", id).eq("autor", uid()).select("id")).length) throw new Error("Só quem postou edita a legenda."); },
    async fixarPost(id, on) { if (!ok(await sb.from("posts").update({ fixado_em: on ? new Date().toISOString() : null }).eq("id", id).eq("autor", uid()).select("id")).length) throw new Error("Só quem postou fixa o post."); },
    async alternarComentarios(id, desligar) { if (!ok(await sb.from("posts").update({ comentarios_off: !!desligar }).eq("id", id).eq("autor", uid()).select("id")).length) throw new Error("Só quem postou muda isso."); },
    async fixados(autor) {
      const ids = (ok(await sb.rpc("fixados", { p_autor: autor })) || []).map((x) => (typeof x === "string" ? x : x.fixados || Object.values(x)[0]));
      return (await Promise.all(ids.map((i) => api.post(i).catch(() => null)))).filter(Boolean);
    },
    async possoComentar(postId) { return ok(await sb.rpc("posso_comentar", { p: postId })) || "ok"; },
    async curtirComentario(id, on) {
      if (on) { const { error } = await sb.from("comentario_curtidas").insert({ comentario_id: id, usuario_id: uid() }); if (error && error.code !== "23505") throw new Error("Não deu para curtir."); }
      else ok(await sb.from("comentario_curtidas").delete().eq("comentario_id", id).eq("usuario_id", uid()));
    },

    // ---------- reações aos Momentos (só o dono vê quem reagiu) ----------
    async reagirClarao(id, emoji) {
      const mud = ok(await sb.from("clarao_reacoes").update({ emoji }).eq("clarao_id", id).eq("usuario_id", uid()).select("clarao_id"));
      if (!mud.length) ok(await sb.from("clarao_reacoes").insert({ clarao_id: id, usuario_id: uid(), emoji }));
    },
    async reacoesClarao(id) {
      const rs = ok(await sb.from("clarao_reacoes").select("usuario_id, emoji, criado_em").eq("clarao_id", id).order("criado_em", { ascending: false }));
      const get = await perfisPorId(rs.map((r) => r.usuario_id)); return rs.map((r) => ({ ...get(r.usuario_id), emoji: r.emoji }));
    },
    limparCachePerfis() { perfisCache.clear(); },
  };
  return m;
}
