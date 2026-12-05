// v0.6 na demonstração: as mesmas regras do banco (migração 8), guardadas só neste aparelho.
const NINA = "d0000000-0000-4000-8000-000000000003", TEO = "d0000000-0000-4000-8000-000000000002", LU = "d0000000-0000-4000-8000-000000000005", DAVI = "d0000000-0000-4000-8000-000000000004";
const CAMPOS = new Set(["capa_url", "cargo", "empresa", "competencias", "experiencia", "formacao", "ocultar_curtidas", "permitir_compartilhar", "aparecer_busca"]);
const maior18 = (iso) => !!iso && new Date(iso + "T12:00:00") <= new Date(new Date().setFullYear(new Date().getFullYear() - 18));

// dados fictícios da v0.6: perfil profissional da Nina, um post fixado e um post sensível
export function semearV06(S) {
  for (const k of ["conexoes", "melhores_amigos", "comentario_curtidas", "clarao_reacoes"]) S[k] ||= [];
  const nina = S.perfis.find((p) => p.id === NINA);
  if (nina) Object.assign(nina, { cargo: "Ceramista e professora", empresa: "Ateliê Barro Vivo", competencias: ["Cerâmica", "Torno", "Esmaltes", "Aulas para iniciantes"],
    experiencia: [{ cargo: "Professora de cerâmica", empresa: "Ateliê Barro Vivo", inicio: "2021", fim: "" }, { cargo: "Assistente de ateliê", empresa: "Casa das Artes", inicio: "2018", fim: "2021" }],
    formacao: [{ curso: "Artes Visuais", instituicao: "UFPE", fim: "2017" }], capa_url: (import.meta.env?.BASE_URL || "/") + "demo/cena4.webp" });
  const pn = S.posts.filter((p) => p.autor === NINA && !p.grupo_id && !p.lampejo).sort((a, b) => (a.criado_em < b.criado_em ? -1 : 1))[0];
  if (pn) pn.fixado_em = new Date(Date.now() - 864e5).toISOString();
  S.posts.push({ id: crypto.randomUUID(), autor: DAVI, grupo_id: null, legenda: "Machucado da trilha de ontem. Nada grave, mas fica o aviso: usem bota! 🩹", midia_tipo: "foto", midia_path: "demo:cena7.webp", criado_em: new Date(Date.now() - 200 * 60000).toISOString(), oculto: false, extras: [], sensivel: true, publico: "todos" });
  S.privados ||= {};
  for (const [id, n] of [[NINA, "1994-03-12"], [TEO, "1990-08-02"], [LU, "1998-11-20"], [DAVI, "1987-05-30"]]) S.privados[id] = { config: {}, genero: null, ...(S.privados[id] || {}), nascimento: n, termos_em: new Date(Date.now() - 30 * 864e5).toISOString() };
  S.conexoes.push({ de: NINA, para: TEO, aceita: true, criado_em: new Date(Date.now() - 5e8).toISOString(), aceita_em: new Date(Date.now() - 4e8).toISOString() });
}

export function metodosV06Demo(c) {
  const { exigir, salvar, perfil, perfilRaw, verPost, verClarao, verPerfil, bloqueio, conectados, notificar, agora, espera, guardar, urlDe, api, silenciei } = c;
  const S = () => c.S;
  const base = { entrar: api.entrar, cadastrar: api.cadastrar, comentarios: api.comentarios };
  const priv = (eu) => (S().privados[eu] ||= { nascimento: null, genero: null, config: {} });
  const conf = (eu, senha) => { if (S().usuarios.find((u) => u.id === eu)?.senha !== senha) throw new Error("Senha atual incorreta."); };
  const parDe = (a, b) => S().conexoes.find((x) => (x.de === a && x.para === b) || (x.de === b && x.para === a));
  const m = {
    async entrar(dados) {
      const r = await base.entrar(dados); const eu = c.uid(); const p = perfilRaw(eu);
      if (p.exclusao_em && p.exclusao_em < new Date().toISOString()) { await api.excluirConta(); throw new Error("Essa conta foi excluída."); }
      return r;
    },
    async cadastrar(dados) {
      const r = await base.cadastrar(dados); const eu = c.uid();
      // para a demonstração mostrar Conexões: o Davi pede conexão
      if (eu && !parDe(eu, DAVI)) { S().conexoes.push({ de: DAVI, para: eu, aceita: false, criado_em: agora(), aceita_em: null }); notificar(eu, DAVI, "conexao_pedido"); salvar(); }
      return r;
    },
    async comentarios(postId) {
      const l = await base.comentarios(postId); const eu = c.uid(); const cc = S().comentario_curtidas;
      return l.map((x) => ({ ...x, curtidas: cc.filter((k) => k.comentario_id === x.id).length, curti: cc.some((k) => k.comentario_id === x.id && k.usuario_id === eu) }));
    },
    // ---------- conta ----------
    async infoConta() {
      const eu = exigir(); const p = perfilRaw(eu), d = priv(eu);
      return { usuario: p.usuario, email: S().usuarios.find((u) => u.id === eu)?.email || "", nascimento: d.nascimento || null, criado_em: p.criado_em, termos_em: d.termos_em || null };
    },
    async conferirSenha(senha) { conf(exigir(), senha); },
    async trocarSenhaSegura(atual, nova) {
      const eu = exigir(); await espera(); if ((nova || "").length < 8) throw new Error("A nova senha precisa ter pelo menos 8 caracteres.");
      conf(eu, atual); S().usuarios.find((u) => u.id === eu).senha = nova; salvar();
    },
    async confirmarDados({ nascimento }) {
      const eu = exigir(); const d = priv(eu); const n = nascimento || d.nascimento;
      if (!maior18(n)) throw new Error("Você precisa ter 18 anos ou mais para usar a Clareira.");
      d.nascimento = n; d.termos_em = agora(); salvar();
    },
    async atualizarCampos(mud) {
      const eu = exigir(); const p = perfilRaw(eu);
      for (const [k, v] of Object.entries(mud)) { if (!CAMPOS.has(k)) throw new Error("Você não tem permissão para fazer isso."); p[k] = v; }
      if ((p.competencias || []).length > 20 || (p.cargo || "").length > 80 || (p.empresa || "").length > 80) throw new Error("Confira o perfil profissional: cargo e empresa até 80 letras, até 20 competências.");
      salvar(); return perfil(eu);
    },
    async trocarCapa(blob) {
      const eu = exigir(); if (!blob) return m.atualizarCampos({ capa_url: null });
      const path = await guardar(eu, blob); await urlDe(path); perfilRaw(eu).capa_url = "idb:" + path; salvar(); return perfil(eu);
    },
    async agendarExclusao(senha) {
      const eu = exigir(); conf(eu, senha); const t = new Date(Date.now() + 30 * 864e5).toISOString();
      perfilRaw(eu).exclusao_em = t; S().push_inscricoes = (S().push_inscricoes || []).filter((x) => x.usuario_id !== eu); salvar(); return t;
    },
    async cancelarExclusao() { const eu = exigir(); delete perfilRaw(eu).exclusao_em; salvar(); },
    async recarregarEu() { return api.eu(); },

    // ---------- conexões ----------
    async conexaoCom(id) { const eu = exigir(); const r = parDe(eu, id); return !r ? null : r.aceita ? "conectados" : r.de === eu ? "enviado" : "recebido"; },
    async pedirConexao(id) {
      const eu = exigir(); if (id === eu || bloqueio(eu, id) || !verPerfil(id)) throw new Error("Você não tem permissão para fazer isso.");
      const r = parDe(eu, id);
      if (r?.aceita) return "conectados";
      if (r && r.de === id) { r.aceita = true; r.aceita_em = agora(); notificar(id, eu, "conexao_aceita"); salvar(); return "conectados"; }
      if (!r) { S().conexoes.push({ de: eu, para: id, aceita: false, criado_em: agora(), aceita_em: null }); notificar(id, eu, "conexao_pedido"); salvar(); }
      // demonstração: as pessoas fictícias aceitam sozinhas depois de alguns segundos
      if ([NINA, TEO, LU, DAVI].includes(id)) setTimeout(() => { const x = parDe(eu, id); if (x && !x.aceita) { x.aceita = true; x.aceita_em = agora(); notificar(eu, id, "conexao_aceita"); salvar(); } }, 4000);
      return "pedido";
    },
    async responderConexao(id, aceitar) {
      const eu = exigir(); const r = S().conexoes.find((x) => x.de === id && x.para === eu && !x.aceita); if (!r) throw new Error("Pedido não encontrado.");
      if (aceitar) { r.aceita = true; r.aceita_em = agora(); notificar(id, eu, "conexao_aceita"); } else S().conexoes = S().conexoes.filter((x) => x !== r);
      salvar();
    },
    async desfazerConexao(id) { const eu = exigir(); S().conexoes = S().conexoes.filter((x) => !((x.de === eu && x.para === id) || (x.de === id && x.para === eu))); salvar(); },
    async pedidosConexao() { const eu = exigir(); return S().conexoes.filter((x) => x.para === eu && !x.aceita && verPerfil(x.de)).map((x) => ({ ...perfil(x.de), pedido_em: x.criado_em })); },
    async pedidosConexaoEnviados() { const eu = exigir(); return S().conexoes.filter((x) => x.de === eu && !x.aceita).map((x) => ({ ...perfil(x.para), pedido_em: x.criado_em })); },
    async minhasConexoes() { const eu = exigir(); return S().conexoes.filter((x) => x.aceita && (x.de === eu || x.para === eu)).map((x) => (x.de === eu ? x.para : x.de)).filter(verPerfil).map(perfil); },

    // ---------- melhores amigos ----------
    async melhoresAmigos() { const eu = exigir(); return S().melhores_amigos.filter((x) => x.dono === eu).map((x) => perfil(x.amigo)); },
    async definirMelhorAmigo(id, on) {
      const eu = exigir(); S().melhores_amigos = S().melhores_amigos.filter((x) => !(x.dono === eu && x.amigo === id));
      if (on) { if (bloqueio(eu, id) || id === eu) throw new Error("Não dá para adicionar essa pessoa."); S().melhores_amigos.unshift({ dono: eu, amigo: id, criado_em: agora() }); }
      salvar(false);
    },
    async candidatosMelhores() {
      const eu = exigir(); const ids = [...new Set([...S().seguidores.filter((x) => x.seguidor === eu).map((x) => x.seguido), ...S().seguidores.filter((x) => x.seguido === eu).map((x) => x.seguidor)])];
      return ids.filter((i) => verPerfil(i) && !bloqueio(eu, i)).map(perfil);
    },

    // ---------- posts ----------
    async editarLegenda(id, legenda) { const eu = exigir(); const p = S().posts.find((x) => x.id === id); if (!p || p.autor !== eu) throw new Error("Só quem postou edita a legenda."); p.legenda = (legenda || "").slice(0, 2200); p.editado_em = agora(); salvar(); },
    async fixarPost(id, on) {
      const eu = exigir(); const p = S().posts.find((x) => x.id === id); if (!p || p.autor !== eu) throw new Error("Só quem postou fixa o post.");
      if (on && (p.grupo_id || p.lampejo)) throw new Error("Só publicações do perfil podem ser fixadas.");
      if (on && !p.fixado_em && S().posts.filter((x) => x.autor === eu && x.fixado_em).length >= 3) throw new Error("Você pode fixar até 3 publicações.");
      p.fixado_em = on ? agora() : null; salvar();
    },
    async alternarComentarios(id, desligar) { const eu = exigir(); const p = S().posts.find((x) => x.id === id); if (!p || p.autor !== eu) throw new Error("Só quem postou muda isso."); p.comentarios_off = !!desligar; salvar(); },
    async fixados(autor) {
      exigir(); const l = S().posts.filter((p) => p.autor === autor && p.fixado_em && !p.grupo_id && verPost(p)).sort((a, b) => (a.fixado_em < b.fixado_em ? 1 : -1)).slice(0, 3);
      return (await Promise.all(l.map((p) => api.post(p.id)))).filter(Boolean);
    },
    async possoComentar(postId) {
      const eu = exigir(); const p = S().posts.find((x) => x.id === postId); if (!verPost(p)) return "bloqueio";
      if (p.comentarios_off && p.autor !== eu) return "desligados"; if (bloqueio(eu, p.autor)) return "bloqueio";
      const v = c.cfg(p.autor).quem_comenta || "todos";
      if (p.autor === eu || v === "todos" || (v === "seguidos" && c.sigoA(eu, p.autor)) || (v === "conexoes" && conectados(p.autor))) return "ok";
      return v === "seguidos" ? "seguidos" : "conexoes";
    },
    async curtirComentario(id, on) {
      const eu = exigir(); const k = S().comentarios.find((x) => x.id === id); if (!k) throw new Error("Comentário não encontrado.");
      const tem = S().comentario_curtidas.some((x) => x.comentario_id === id && x.usuario_id === eu);
      if (on && !tem) { if (!verPost(S().posts.find((p) => p.id === k.post_id))) throw new Error("Você não tem permissão para fazer isso."); S().comentario_curtidas.push({ comentario_id: id, usuario_id: eu, criado_em: agora() }); notificar(k.autor, eu, "curtida_comentario", { post_id: k.post_id, comentario_id: id }); }
      if (!on) S().comentario_curtidas = S().comentario_curtidas.filter((x) => !(x.comentario_id === id && x.usuario_id === eu));
      salvar();
    },

    // ---------- reações aos Momentos ----------
    async reagirClarao(id, emoji) {
      const eu = exigir(); const k = S().claroes.find((x) => x.id === id); if (!verClarao(k) || k.autor === eu) throw new Error("Você não pode reagir a este Momento.");
      const r = S().clarao_reacoes.find((x) => x.clarao_id === id && x.usuario_id === eu);
      if (r) r.emoji = emoji; else { S().clarao_reacoes.push({ clarao_id: id, usuario_id: eu, emoji, criado_em: agora() }); notificar(k.autor, eu, "reacao_clarao", { clarao_id: id }); }
      salvar();
    },
    async reacoesClarao(id) {
      const eu = exigir(); const k = S().claroes.find((x) => x.id === id); if (!k || k.autor !== eu) return [];
      return S().clarao_reacoes.filter((x) => x.clarao_id === id).map((x) => ({ ...perfil(x.usuario_id), emoji: x.emoji }));
    },
    silenciado: (id) => silenciei(id),
  };
  return m;
}
